#include "vendor/mahjong/fan_calculator.h"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <algorithm>
#include <array>

using namespace godot;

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

struct Search {
    calculate_param_t param{};
    std::array<int, 34> used{};
    std::array<int, 4> assigned{}, witness{};
    int joker_count = 0, natural_count = 0, best = 0;
    bool winning_joker = false;
    fan_table_t breakdown{};

    void score(int win_index) {
        int index = natural_count;
        for (int i = 0; i < joker_count; ++i) {
            if (i == win_index) param.win_tile = native_tile(assigned[i]);
            else param.hand_tiles.standing_tiles[index++] = native_tile(assigned[i]);
        }
        fan_table_t current{};
        const int fan = calculate_fan(&param, &current);
        if (fan > best) {
            best = fan;
            witness = assigned;
            std::copy(std::begin(current), std::end(current), std::begin(breakdown));
        }
    }

    void substitute(int depth, int first) {
        if (depth == joker_count) {
            if (!winning_joker) score(-1);
            else for (int i = 0; i < joker_count; ++i) {
                // The winning face affects waits, concealed pungs and Nine Gates.
                if (i == 0 || assigned[i] != assigned[i-1]) score(i);
            }
            return;
        }
        for (int face = first; face < 34; ++face) {
            if (used[face] == 4) continue;
            ++used[face];
            assigned[depth] = face;
            substitute(depth + 1, face);
            --used[face];
        }
    }
};

class McrCalculator : public RefCounted {
    GDCLASS(McrCalculator, RefCounted)
protected:
    static void _bind_methods() {
        ClassDB::bind_static_method("McrCalculator", D_METHOD("catalog"), &McrCalculator::catalog);
        ClassDB::bind_static_method("McrCalculator", D_METHOD("evaluate", "hand", "packs", "wildcard", "win", "flags", "seat", "round_wind", "flowers"), &McrCalculator::evaluate);
    }
public:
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
            int wildcard, int win, int flags, int seat, int round_wind, int flowers) {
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
        auto physical = s.used;
        bool found_win = false;
        for (int i = 0; i < hand.size(); ++i) {
            const int face = hand[i];
            if (face < 0 || face >= 34 || ++physical[face] > 4) return {};
            const bool winning = !found_win && face == win;
            found_win |= winning;
            if (face == wildcard) {
                ++s.joker_count;
                continue;
            }
            ++s.used[face];
            if (!winning) {
                if (s.natural_count >= 13) return {};
                s.param.hand_tiles.standing_tiles[s.natural_count++] = native_tile(face);
            }
        }
        if (!found_win || *std::max_element(physical.begin(), physical.end()) > 4) return {};
        s.param.win_tile = native_tile(win);
        s.winning_joker = win == wildcard;
        s.substitute(0, 0);
        if (s.best - flowers < 8) return {};
        Dictionary result, details;
        PackedStringArray patterns;
        PackedInt32Array substitutions;
        for (int id = 1; id < FAN_TABLE_SIZE; ++id) {
            if (!s.breakdown[id]) continue;
            const String name = fan_label(id);
            const int subtotal = fan_value<>::table[id] * s.breakdown[id];
            details[name] = subtotal;
            patterns.append(name + String(" ") + String::num_int64(subtotal));
        }
        for (int i = 0; i < s.joker_count; ++i) substitutions.append(s.witness[i]);
        result["fan"] = s.best;
        result["details"] = details;
        result["patterns"] = patterns;
        result["substitutions"] = substitutions;
        return result;
    }
};

void initialize(ModuleInitializationLevel level) {
    if (level == MODULE_INITIALIZATION_LEVEL_SCENE) ClassDB::register_class<McrCalculator>();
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
