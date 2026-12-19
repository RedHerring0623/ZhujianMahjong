#include "vendor/mahjong/fan_calculator.h"
#include "guided_draw.h"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <algorithm>
#include <array>
#include <vector>

using namespace godot;

#ifdef _WIN32
void register_mahjong_login_store();
#endif
#ifdef MAHJONG_LOCAL_DB
void register_mahjong_database();
#endif

namespace {
using namespace mahjong;
static_assert(FAN_TABLE_SIZE == 82, "81 scoring entries plus FAN_NONE");

tile_t native_tile(int face) {
    static constexpr suit_t suits[] = {TILE_SUIT_CHARACTERS, TILE_SUIT_DOTS, TILE_SUIT_BAMBOO, TILE_SUIT_HONORS};
    return make_tile(suits[face / 9], face % 9 + 1);
}

String fan_label(int id) {
    if (id == EDGE_WAIT) return String::utf8(u8"边张");
    if (id == CLOSED_WAIT) return String::utf8(u8"坎张");
    if (id == SINGLE_WAIT) return String::utf8(u8"单钓将");
    return String::utf8(fan_name<>::text[id]);
}

int face_index(tile_t tile) {
    static constexpr int offset[] = {0, 0, 18, 9, 27};
    return offset[tile_get_suit(tile)] + tile_get_rank(tile) - 1;
}

PackedInt32Array group_faces(pack_t pack) {
    const int tile = face_index(pack_get_tile(pack));
    const int type = pack_get_type(pack);
    PackedInt32Array group;
    if (type == PACK_TYPE_CHOW) {
        for (int face = tile - 1; face <= tile + 1; ++face) group.append(face);
    } else {
        const int count = type == PACK_TYPE_PAIR ? 2 : type == PACK_TYPE_KONG ? 4 : 3;
        for (int i = 0; i < count; ++i) group.append(tile);
    }
    return group;
}

using JokerAssignments = std::array<int, 14>;

Dictionary score_result(int fan, const fan_table_t &counts, const fan_table_t &matched, const JokerAssignments &assigned, int jokers) {
    Dictionary result, details, included;
    PackedStringArray patterns;
    PackedInt32Array substitutions;
    for (int id = 1; id < FAN_TABLE_SIZE; ++id) {
        if (!counts[id]) {
            if (matched[id]) included[fan_label(id)] = int(fan_value<>::table[id]);
            continue;
        }
        const String name = fan_label(id);
        const int subtotal = fan_value<>::table[id] * counts[id];
        details[name] = subtotal;
        patterns.append(name + String(" ") + String::num_int64(subtotal));
    }
    for (int i = 0; i < jokers; ++i) substitutions.append(assigned[i]);
    result["fan"] = fan;
    result["details"] = details;
    result["included"] = included;
    result["patterns"] = patterns;
    result["substitutions"] = substitutions;
    return result;
}

struct Search {
    calculate_param_t param{};
    std::array<int, 34> used{};
    std::array<int, 34> fixed{}; // Copies already committed to melds.
    enum Form { SETS = 1, PAIRS = 2, ORPHANS = 4, UNCONNECTED = 8 };
    std::array<int, 5> untouched_suffix{};
    JokerAssignments assigned{}, witness{};
    int joker_count = 0, natural_count = 0, best = 0;
    bool winning_joker = false;
    fan_table_t breakdown{};
    fan_table_t best_matches{};
    bool list_options = false;
    bool first_win_only = false;
    std::vector<std::pair<int, Dictionary>> options;

    Array groups_for(const pack_t *packs, const fan_table_t &counts) const {
        Array groups;
        if (packs) {
            for (int i = 0; i < 5; ++i) groups.append(group_faces(packs[i]));
            return groups;
        }
        const auto &hand = param.hand_tiles;
        for (int i = 0; i < hand.pack_count; ++i) groups.append(group_faces(hand.fixed_packs[i]));
        PackedInt32Array tiles;
        for (int i = 0; i < hand.tile_count; ++i) tiles.append(face_index(hand.standing_tiles[i]));
        tiles.append(face_index(param.win_tile));
        tiles.sort();
        const bool pairs = counts[SEVEN_PAIRS] || counts[SEVEN_SHIFTED_PAIRS];
        for (int first = 0; first < tiles.size();) {
            int end = first + 1;
            if (pairs) ++end;
            else while (end < tiles.size() && tiles[end] / 9 == tiles[first] / 9) ++end;
            groups.append(tiles.slice(first, end));
            first = end;
        }
        return groups;
    }

    static void collect(void *context, int base, const fan_table_t &counts, const fan_table_t &matched, const pack_t *packs) {
        if (base < 1) return;
        auto &s = *static_cast<Search *>(context);
        fan_table_t with_flowers;
        std::copy(std::begin(counts), std::end(counts), std::begin(with_flowers));
        with_flowers[FLOWER_TILES] = s.param.flower_count;
        const int total = base + s.param.flower_count;
        Dictionary option = score_result(total, with_flowers, matched, s.assigned, s.joker_count);
        option["groups"] = s.groups_for(packs, counts);
        option["win_as"] = face_index(s.param.win_tile);
        s.options.emplace_back(total, option);
    }

    void score(int win_index) {
        int index = natural_count;
        for (int i = 0; i < joker_count; ++i) {
            if (i == win_index) param.win_tile = native_tile(assigned[i]);
            else param.hand_tiles.standing_tiles[index++] = native_tile(assigned[i]);
        }
        fan_table_t current{};
        fan_table_t matched{};
        const int fan = calculate_fan(&param, &current, list_options ? collect : nullptr, this, &matched);
        if (fan > best) {
            best = fan;
            witness = assigned;
            std::copy(std::begin(current), std::end(current), std::begin(breakdown));
            std::copy(std::begin(matched), std::end(matched), std::begin(best_matches));
        }
    }

    // Jokers are assigned in face order. Once we leave a suit its counts are
    // final. Drop families that cannot win, leaving all scoring to the MCR library.
    int possible_forms(int suit) const {
        int count = 0, rank_sum = 0, knitted_class = -1, honor_pairs = 0;
        int forms = SETS | PAIRS | ORPHANS | UNCONNECTED;
        const int first = 9 * suit, end = std::min(first + 9, 34);
        for (int face = first; face < end; ++face) {
            const int n = used[face] - fixed[face], rank = face - first;
            count += n;
            rank_sum += rank * n;
            if (n % 2) forms &= ~PAIRS;
            const bool required_orphan = suit == 3 || rank == 0 || rank == 8;
            if (required_orphan ? (n == 0 || n > 2) : n != 0) forms &= ~ORPHANS;
            if (n > 1) forms &= ~UNCONNECTED;
            if (suit == 3) {
                if (n % 3 == 1) forms &= ~SETS;
                if (n % 3 == 2) ++honor_pairs;
            } else if (n > 0) {
                if (knitted_class >= 0 && rank % 3 != knitted_class) forms &= ~UNCONNECTED;
                knitted_class = rank % 3;
            }
        }
        // Chows, pungs and each suit of a knitted straight all contribute
        // three tiles with rank sum divisible by three. Only a pair differs.
        if (count % 3 == 1 || honor_pairs > 1 ||
            (suit != 3 && count % 3 == 0 && rank_sum % 3 != 0)) forms &= ~SETS;
        return forms;
    }

    void substitute(int depth, int first, int forms) {
        if (depth == joker_count) {
            const int suit = first / 9;
            if (joker_count >= 3 && !(forms & untouched_suffix[suit + 1] & possible_forms(suit))) return;
            if (!winning_joker) score(-1);
            else for (int i = 0; i < joker_count; ++i) {
                // The winning face affects waits, concealed pungs and Nine Gates.
                if (i == 0 || assigned[i] != assigned[i-1]) score(i);
                if (first_win_only && best > 0) return;
            }
            return;
        }
        for (int face = first; face < 34; ++face) {
            if (joker_count >= 3 && face != first && face % 9 == 0) {
                forms &= possible_forms(face / 9 - 1);
                if (!forms) break;
            }
            if (used[face] == 4) continue;
            ++used[face];
            assigned[depth] = face;
            substitute(depth + 1, face, forms);
            --used[face];
            if (first_win_only && best > 0) return;
        }
    }
};

class McrCalculator : public RefCounted {
    GDCLASS(McrCalculator, RefCounted)
protected:
    static void _bind_methods() {
        ClassDB::bind_static_method("McrCalculator", D_METHOD("catalog"), &McrCalculator::catalog);
        ClassDB::bind_static_method("McrCalculator", D_METHOD("discard_routes", "hand", "unseen", "fixed", "joker", "melds", "has_chow"), &McrCalculator::discard_routes);
        ClassDB::bind_static_method("McrCalculator", D_METHOD("bot_routes", "hand", "unseen", "fixed", "joker", "melds", "has_chow"), &McrCalculator::bot_routes);
        ClassDB::bind_static_method("McrCalculator", D_METHOD("guided_pools", "hand", "stock", "fixed", "joker", "melds", "has_chow"), &McrCalculator::guided_pools);
        ClassDB::bind_static_method("McrCalculator", D_METHOD("evaluate", "hand", "packs", "wildcard", "win", "flags", "seat", "round_wind", "flowers", "list_options", "first_win_only"), &McrCalculator::evaluate, DEFVAL(false), DEFVAL(false));
    }
public:
    // Each legal discard yields the shortest reachable distance and a 34-bit
    // mask of faces that shorten it. Stock is the viewer's unseen population.
    // The planner and the scorer both use -1 for a natural-only hand.
    static Dictionary discard_routes(const PackedInt32Array &hand, const PackedInt32Array &unseen,
            const PackedInt32Array &fixed, int joker, int melds, bool has_chow) {
        return routes(hand, unseen, fixed, joker, melds, has_chow, false);
    }
    // A waiting hand uses key -1. A drawn hand returns a row per discard.
    // Each row starts with the overall distance and mask, then both fields
    // for every family in guided::Route order.
    static Dictionary bot_routes(const PackedInt32Array &hand, const PackedInt32Array &unseen,
            const PackedInt32Array &fixed, int joker, int melds, bool has_chow) {
        return routes(hand, unseen, fixed, joker, melds, has_chow, true);
    }
    static Dictionary routes(const PackedInt32Array &hand, const PackedInt32Array &unseen,
            const PackedInt32Array &fixed, int joker, int melds, bool has_chow, bool detailed) {
        if (hand.size() != 34 || unseen.size() != 34 || fixed.size() != 34 ||
                joker < -1 || joker >= 34 || melds < 0 || melds > 4) return {};
        guided::Counts h{}, w{}, f{};
        int tiles = 0;
        for (int t = 0; t < 34; ++t) {
            h[t] = hand[t]; w[t] = unseen[t]; f[t] = fixed[t];
            if (h[t] < 0 || h[t] > 14 || w[t] < 0 || w[t] > 4 || f[t] < 0 || f[t] > 4) return {};
            tiles += h[t];
        }
        bool waiting = detailed && tiles == 13 - 3 * melds;
        if ((!waiting && tiles != 14 - 3 * melds) || (joker >= 0 && h[joker] + w[joker] > 4)) return {};
        guided::Planner planner(h, w, f, joker, melds, has_chow);
        planner.compact_routes = detailed;
        Dictionary result;
        auto add = [&](int t) {
            auto view = planner.evaluate(t);
            auto route = view.overall();
            PackedInt64Array pair;
            pair.append(route.cost);
            pair.append(static_cast<int64_t>(route.outs));
            if (detailed) {
                for (auto &path : view.route) {
                    pair.append(path.cost);
                    pair.append(static_cast<int64_t>(path.outs));
                }
            }
            result[t] = pair;
        };
        if (waiting) {
            add(-1);
        } else for (int t = 0; t < 34; ++t) {
            if (!h[t]) continue;
            int &count = t == joker ? planner.own_jokers : planner.held[t];
            --count;
            add(t);
            ++count;
        }
        return result;
    }
    static PackedInt32Array guided_pools(const PackedInt32Array &hand, const PackedInt32Array &stock,
            const PackedInt32Array &fixed, int joker, int melds, bool has_chow) {
        if (hand.size() != 34 || stock.size() != 34 || fixed.size() != 34 || joker < -1 || joker >= 34 ||
            melds < 0 || melds > 4) return {};
        guided::Counts h{}, w{}, f{};
        int tiles = 0;
        for (int t = 0; t < 34; ++t) {
            if (hand[t] < 0 || hand[t] > 13 || stock[t] < 0 || stock[t] > 4 ||
                fixed[t] < 0 || fixed[t] > 4) return {};
            h[t] = hand[t];
            w[t] = stock[t];
            f[t] = fixed[t];
            tiles += h[t];
        }
        if (tiles != 13 - 3*melds || (joker >= 0 && h[joker] + w[joker] > 4)) return {};
        guided::Mask advances = 0;
        auto classes = guided::Planner(h, w, f, joker, melds, has_chow).classify(advances);
        PackedInt32Array result;
        for (int t = 0; t < 34; ++t) {
            // Low three bits are the pool. Bit 3 marks a faster route to a win.
            result.append(classes[t] | ((advances & guided::bit(t)) ? 8 : 0));
        }
        return result;
    }
    static Array catalog() {
        Array result;
        for (int id = 1; id < FAN_TABLE_SIZE; ++id) {
            Dictionary entry;
            entry["name"] = fan_label(id);
            entry["value"] = fan_value<>::table[id];
            result.append(entry);
        }
        return result;
    }

    static Dictionary evaluate(const PackedInt32Array &hand, const PackedInt32Array &packs,
            int wildcard, int win, int flags, int seat, int round_wind, int flowers, bool list_options, bool first_win_only) {
        Search s;
        const int melds = packs.size() / 2;
        if (packs.size() % 2 || melds > 4 || hand.size() != 14 - 3*melds ||
            win < 0 || win >= 34 || wildcard < -1 || wildcard >= 34 ||
            seat < 0 || seat > 3 || round_wind < 0 || round_wind > 3 || flowers < 0 || flowers > 8) return {};
        s.param.hand_tiles.pack_count = melds;
        s.param.hand_tiles.tile_count = hand.size() - 1;
        s.param.win_flag = static_cast<win_flag_t>(flags);
        s.param.seat_wind = static_cast<wind_t>(seat);
        s.param.prevalent_wind = static_cast<wind_t>(round_wind);
        s.param.flower_count = flowers;
        for (int i = 0; i < melds; ++i) {
            const int kind = packs[2*i], face = packs[2*i+1];
            if (face < 0 || face >= 34 || kind < 1 || kind > 4) return {};
            if (kind == PACK_TYPE_CHOW && (face >= 27 || face % 9 == 0 || face % 9 == 8)) return {};
            const int type = std::min(kind, int(PACK_TYPE_KONG));
            s.param.hand_tiles.fixed_packs[i] = make_pack(kind == 4 ? 0 : 1, type, native_tile(face));
            for (int j = 0; j < (type == PACK_TYPE_KONG ? 4 : 3); ++j)
                ++s.used[type == PACK_TYPE_CHOW ? face - 1 + j : face];
        }
        if (*std::max_element(s.used.begin(), s.used.end()) > 4) return {};
        s.fixed = s.used;
        bool found_win = false;
        for (int i = 0; i < hand.size(); ++i) {
            const int face = hand[i];
            if (face < 0 || face >= 34) return {};
            const bool winning = !found_win && face == win;
            found_win |= winning;
            if (face == wildcard) {
                ++s.joker_count;
                continue;
            }
            if (++s.used[face] > 4) return {};
            if (!winning) {
                if (s.natural_count >= 13) return {};
                s.param.hand_tiles.standing_tiles[s.natural_count++] = native_tile(face);
            }
        }
        if (!found_win) return {};
        s.param.win_tile = native_tile(win);
        s.winning_joker = win == wildcard;
        s.list_options = list_options;
        s.first_win_only = first_win_only && !list_options && flowers == 0;
        const int forms = melds ? Search::SETS : Search::SETS | Search::PAIRS | Search::ORPHANS | Search::UNCONNECTED;
        if (s.joker_count >= 3) {
            s.untouched_suffix[4] = forms;
            for (int suit = 3; suit >= 0; --suit)
                s.untouched_suffix[suit] = s.untouched_suffix[suit + 1] & s.possible_forms(suit);
        }
        s.substitute(0, 0, forms);
        if (s.best - flowers < 1) return {};
        Dictionary result = score_result(s.best, s.breakdown, s.best_matches, s.witness, s.joker_count);
        if (list_options) {
            std::stable_sort(s.options.begin(), s.options.end(),
                [](const auto &a, const auto &b) { return a.first > b.first; });
            Array options;
            for (const auto &entry : s.options) options.append(entry.second);
            result["options"] = options;
        }
        return result;
    }
};

void initialize(ModuleInitializationLevel level) {
    if (level != MODULE_INITIALIZATION_LEVEL_SCENE) return;
    ClassDB::register_class<McrCalculator>();
#ifdef MAHJONG_LOCAL_DB
    register_mahjong_database();
#endif
#ifdef _WIN32
    register_mahjong_login_store();
#endif
}
void terminate(ModuleInitializationLevel) {}
} // namespace

extern "C" GDExtensionBool GDE_EXPORT mahjong_mcr_init(GDExtensionInterfaceGetProcAddress proc,
        GDExtensionClassLibraryPtr library, GDExtensionInitialization *initialization) {
    GDExtensionBinding::InitObject init(proc, library, initialization);
    init.register_initializer(initialize);
    init.register_terminator(terminate);
    init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
    return init.init();
}
