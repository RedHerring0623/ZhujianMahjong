#pragma once
#include <algorithm>
#include <array>
#include <cstdint>
#include <unordered_map>
#include <vector>

// A target is a complete concealed shape compatible with the exposed melds.
// Its cost is the number of missing natural tiles. Missing copies beyond live
// stock must be covered by jokers. Tied minima retain the union of their outs.
namespace guided {
using Counts = std::array<int, 34>;
using Mask = uint64_t;
inline Mask bit(int t) { return Mask(1) << t; }
constexpr int never = 40;
struct Best {
    int cost = never;
    Mask outs = 0;
    void offer(int value, Mask mask) {
        if (value < cost) {
            cost = value;
            outs = mask;
        } else if (value == cost)
            outs |= mask;
    }
    int after(int t) const { return cost - int(bool(outs & bit(t))); }
};

enum Route { ordinary, pungs, pairs, pure, mixed, special, routes };
struct View {
    std::array<Best, routes> route;
    Best overall() const {
        Best best;
        for (auto &r : route)
            best.offer(r.cost, r.outs);
        return best;
    }
    int potential(int draw = -1) const {
        int best = 0;
        for (auto r : {pungs, pairs, pure, mixed}) {
            int d = draw < 0 ? route[r].cost : route[r].after(draw);
            int fan = (r == pairs || r == pure) ? 24 : 6;
            if (d < 16)
                best = std::max(best, fan << (15 - std::max(0, d)));
        }
        return best;
    }
};

// For a fixed suit and target family, enumerate possible local layouts.
// Gaps and joker debt are updated for the affected face only.
struct Part {
    int groups, heads, debt;
    Best best;
};
struct Local {
    int offset, size, budget, max_groups;
    const Counts &held, &wall, &fixed;
    std::array<int, 9> target{};
    int gap = 0, debt = 0;
    Mask missing = 0;
    std::vector<Part> parts;
    int slot[8][2][5];
    Local(int suit, int b, int limit, const Counts &h, const Counts &w, const Counts &f)
        : offset(9 * suit), size(suit == 3 ? 7 : 9), budget(b), max_groups(limit), held(h), wall(w), fixed(f) {
        for (auto &g : slot)
            for (auto &p : g)
                std::fill(std::begin(p), std::end(p), -1);
    }
    void change(int r, int delta) {
        int t = offset + r, before = target[r], after = before + delta;
        int stock = held[t] + wall[t];
        gap += std::max(0, after - held[t]) - std::max(0, before - held[t]);
        debt += std::max(0, after - stock) - std::max(0, before - stock);
        target[r] = after;
        if (after > held[t])
            missing |= bit(t);
        else
            missing &= ~bit(t);
    }
    void record(int groups, int heads) {
        int &index = slot[groups][heads][debt];
        if (index < 0) {
            index = int(parts.size());
            parts.push_back({groups, heads, debt, {}});
        }
        parts[index].best.offer(gap, missing);
    }
    bool fits(int r, int n) const { return target[r] + n + fixed[offset + r] <= 4; }
    void groups(int start, int count, int head, bool only_pungs, bool seven) {
        if (debt > budget)
            return;
        record(count, head);
        if (count == max_groups)
            return;
        int n = seven ? 2 : 3;
        int end = size + ((!only_pungs && !seven && size == 9) ? 7 : 0);
        for (int id = start; id < end; ++id) {
            if (id < size) {
                if (!fits(id, n))
                    continue;
                change(id, n);
                groups(id, count + 1, head, only_pungs, seven);
                change(id, -n);
            } else {
                int r = id - size;
                if (!fits(r, 1) || !fits(r + 1, 1) || !fits(r + 2, 1))
                    continue;
                for (int k = r; k <= r + 2; ++k)
                    change(k, 1);
                groups(id, count + 1, head, only_pungs, seven);
                for (int k = r; k <= r + 2; ++k)
                    change(k, -1);
            }
        }
    }
    void build(bool only_pungs, bool seven, int knitted) {
        if (knitted >= 0 && size == 9)
            for (int r = knitted; r < 9; r += 3) {
                if (!fits(r, 1))
                    return;
                change(r, 1);
            }
        groups(0, 0, 0, only_pungs, seven);
        if (seven)
            return;
        for (int r = 0; r < size; ++r)
            if (fits(r, 2)) {
                change(r, 2);
                groups(0, 0, 1, only_pungs, false);
                change(r, -2);
            }
    }

    // The bot compares many hypothetical hands. For long layouts merge
    // equivalent prefixes after each rank instead of enumerating whole suits.
    // Only the two unfinished chow tails, group/head counts and debt affect
    // the suffix. Equal minima must keep the union of their improving faces.
    void compact(bool only_pungs, bool seven) {
        struct Prefix {
            int groups, heads, debt, now, next;
            Best best;
        };
        std::vector<Prefix> rows = {{0, 0, 0, 0, 0, {0, 0}}}, out;
        rows.reserve(100);
        out.reserve(100);
        for (int r = 0; r < size; ++r) {
            int16_t index[8 * 2 * 5 * 5 * 5];
            std::fill(std::begin(index), std::end(index), int16_t(-1));
            out.clear();
            int t = offset + r, capacity = 4 - fixed[t], stock = held[t] + wall[t];
            for (auto &row : rows) {
                int room = capacity - row.now;
                if (room < 0) continue;
                int left = max_groups - row.groups;
                int starts = (only_pungs || seven || size != 9 || r > 6) ? 0 : std::min(room, left);
                for (int s = 0; s <= starts; ++s) {
                    // A face can contain a pair, a pung or (in seven pairs)
                    // two pairs. It can never contain both head and pung.
                    for (int same : {0, 2, seven ? 4 : 3}) {
                        if (s + same > room) break;
                        int heads = row.heads + int(same == 2 && !seven);
                        int groups = row.groups + s + (seven ? same / 2 : int(same == 3));
                        if (heads > 1 || groups > max_groups) continue;
                        int count = row.now + s + same;
                        int d = row.debt + std::max(0, count - stock);
                        if (d > budget) break;
                        int a = row.next + s;
                        int key = (((groups * 2 + heads) * 5 + d) * 5 + a) * 5 + s;
                        if (index[key] < 0) {
                            index[key] = int16_t(out.size());
                            out.push_back({groups, heads, d, a, s, {}});
                        }
                        int need = std::max(0, count - held[t]);
                        out[index[key]].best.offer(row.best.cost + need, row.best.outs | (need ? bit(t) : 0));
                    }
                }
            }
            rows.swap(out);
        }
        for (auto &row : rows)
            parts.push_back({row.groups, row.heads, row.debt, row.best});
    }
};

struct Planner {
    Counts held, wall, fixed;
    int joker, melds, fixed_suits, live_jokers, own_jokers;
    bool has_chow, compact_routes = false;
    // At most one pre-draw face is removed per evaluation. Cache the other
    // suits across the legal discards of this particular draw.
    std::unordered_map<int, std::vector<Part>> cache;
    Planner(Counts h, Counts w, Counts f, int j, int m, bool chow)
        : held(h), wall(w), fixed(f), joker(j), melds(m), fixed_suits(0), live_jokers(j < 0 ? 0 : w[j]),
          own_jokers(j < 0 ? 0 : h[j]), has_chow(chow) {
        if (j >= 0)
            held[j] = wall[j] = 0;
        for (int i = 0; i < 34; ++i)
            if (f[i])
                fixed_suits |= 1 << (i / 9);
    }
    const std::vector<Part> &local(int suit, int discard, int mode, int limit) {
        int removed = discard >= 0 && discard / 9 == suit && discard != joker ? discard % 9 + 1 : 0;
        int key = (((suit * 10 + removed) * 8 + mode) * 8 + limit) * 6 + own_jokers;
        auto it = cache.find(key);
        if (it != cache.end())
            return it->second;
        Local l(suit, own_jokers + live_jokers, limit, held, wall, fixed);
        if (compact_routes && mode < 3 && limit >= 3)
            l.compact(mode == 1, mode == 2);
        else
            l.build(mode == 1, mode == 2, mode >= 3 ? mode - 3 : -1);
        return cache.emplace(key, std::move(l.parts)).first->second;
    }
    Best finish(Best raw) const {
        if (raw.cost == never)
            return raw;
        raw.cost = std::max(0, raw.cost - own_jokers);
        if (raw.cost && live_jokers)
            raw.outs |= bit(joker);
        return raw;
    }
    Best combine(int discard, int mode, int limit, int allowed, const std::array<int, 3> *knit = nullptr,
                 bool require_mixed = false, bool head_reserved = false) {
        if (fixed_suits & ~allowed)
            return {};
        // Key encodes groups already assigned, presence of head, and joker debt.
        Best states[2][8][2][5]{};
        states[0][0][0][0] = {0, 0};
        int side = 0, heads = mode == 2 || head_reserved ? 0 : 1, budget = own_jokers + live_jokers;
        for (int s = 0; s < 4; ++s) {
            if (!(allowed & (1 << s)))
                continue;
            auto &next = states[1 - side];
            for (int g = 0; g <= limit; ++g)
                for (int p = 0; p <= heads; ++p)
                    for (int d = 0; d <= budget; ++d)
                        next[g][p][d] = {};
            int local_mode = knit && s < 3 ? 3 + (*knit)[s] : mode;
            for (const auto &part : local(s, discard, local_mode, limit)) {
                if (require_mixed && !(fixed_suits & (1 << s)) && !part.groups && !part.heads)
                    continue;
                for (int g = 0; g + part.groups <= limit; ++g)
                    for (int p = 0; p + part.heads <= heads; ++p)
                        for (int d = 0; d + part.debt <= budget; ++d) {
                            const Best &old = states[side][g][p][d];
                            if (old.cost < never)
                                next[g + part.groups][p + part.heads][d + part.debt].offer(
                                    old.cost + part.best.cost, old.outs | part.best.outs);
                        }
            }
            side = 1 - side;
        }
        Best best;
        for (int d = 0; d <= budget; ++d) {
            auto &b = states[side][limit][heads][d];
            best.offer(b.cost, b.outs);
        }
        return finish(best);
    }
    void terminals_and_knitted(View &v, int discard) {
        // Thirteen orphans: thirteen required faces and a duplicate of one.
        // Unconnected: any fourteen distinct faces of a knitted 9 plus 7 honors.
        auto unique_target = [&](Mask required, int size, bool orphans) {
            int natural = 0, available = 0;
            Mask absent = 0;
            for (int t = 0; t < 34; ++t)
                if (required & bit(t)) {
                    natural += held[t] > 0;
                    available += held[t] + wall[t] > 0;
                    if (!held[t])
                        absent |= bit(t);
                }
            if (!orphans) {
                if (available + own_jokers + live_jokers >= size) {
                    Best b = finish({std::max(0, size - natural), absent});
                    v.route[special].offer(b.cost, b.outs);
                }
            } else
                for (int t = 0; t < 34; ++t)
                    if (required & bit(t)) {
                        if (available + int(held[t] + wall[t] >= 2) + own_jokers + live_jokers < size)
                            continue;
                        Best b =
                            finish({size - natural - int(held[t] >= 2), absent | (held[t] < 2 ? bit(t) : 0)});
                        v.route[special].offer(b.cost, b.outs);
                    }
        };
        Mask honors = ((Mask(1) << 7) - 1) << 27;
        if (!melds)
            unique_target(honors | bit(0) | bit(8) | bit(9) | bit(17) | bit(18) | bit(26), 14, true);
        std::array<int, 3> pattern{0, 1, 2};
        do {
            if (!melds) {
                Mask required = honors;
                for (int s = 0; s < 3; ++s)
                    for (int r = pattern[s]; r < 9; r += 3)
                        required |= bit(9 * s + r);
                unique_target(required, 14, false);
            }
            auto b = combine(discard, 0, 1 - melds, 15, &pattern);
            v.route[special].offer(b.cost, b.outs);
        } while (std::next_permutation(pattern.begin(), pattern.end()));
    }
    View evaluate(int discard) {
        View v;
        v.route[ordinary] = combine(discard, 0, 4 - melds, 15);
        if (!has_chow)
            v.route[pungs] = combine(discard, 1, 4 - melds, 15);
        if (!melds)
            v.route[pairs] = combine(discard, 2, 7, 15);
        for (int s = 0; s < 3; ++s)
            for (int honors = 0; honors <= 1; ++honors) {
                int allowed = (1 << s) | (honors << 3);
                auto &r = v.route[honors ? mixed : pure];
                for (int mode : {0, 2}) {
                    if (mode == 2 && melds)
                        continue;
                    auto b = combine(discard, mode, mode == 2 ? 7 : 4 - melds, allowed, nullptr, honors);
                    r.offer(b.cost, b.outs);
                }
            }
        if (melds <= 1)
            terminals_and_knitted(v, discard);
        return v;
    }
    bool completes_set(int t) const {
        if (held[t] >= 2)
            return true;
        if (t >= 27)
            return false;
        for (int a = std::max(t - t % 9, t - 2); a <= std::min(t, t - t % 9 + 6); ++a) {
            bool ok = true;
            for (int k = a; k < a + 3; ++k)
                if (k != t && !held[k])
                    ok = false;
            if (ok)
                return true;
        }
        return false;
    }
    // Pin the new pair/chow/pung to the final layout. The remaining tiles
    // include one surplus tile: when the gap is positive one such tile can
    // always be discarded without breaking the pinned group.
    bool can_keep(int t, const std::vector<int> &support, int limit) const {
        bool pair = support.size() == 1;
        Counts h = held, w = wall, f = fixed;
        if (joker >= 0) {
            h[joker] = own_jokers;
            w[joker] = live_jokers;
        }
        --w[t];
        ++f[t];
        for (int face : support) {
            --h[face];
            ++f[face];
        }
        if (*std::max_element(f.begin(), f.end()) > 4)
            return false;
        int open = melds + int(!pair);
        if (open > 4)
            return false;
        Planner sub(h, w, f, joker, open, has_chow);
        if (sub.combine(-1, 0, 4 - open, 15, nullptr, false, pair).cost <= limit)
            return true;
        if (pair && !open && sub.combine(-1, 2, 6, 15).cost <= limit)
            return true;
        if (open <= 1) {
            std::array<int, 3> k{0, 1, 2};
            do {
                if (sub.combine(-1, 0, 1 - open, 15, &k, false, pair).cost <= limit)
                    return true;
            } while (std::next_permutation(k.begin(), k.end()));
        }
        if (pair && !melds && (t >= 27 || t % 9 == 0 || t % 9 == 8)) {
            int gap = 0, debt = 0;
            for (int i = 0; i < 34; ++i)
                if (i != t && (i >= 27 || i % 9 == 0 || i % 9 == 8)) {
                    gap += !sub.held[i];
                    debt += !sub.held[i] && !sub.wall[i];
                }
            if (debt <= sub.own_jokers + sub.live_jokers && gap - sub.own_jokers <= limit)
                return true;
        }
        // A new pair may also be the first two tiles of an attainable pung.
        if (pair && melds < 4 && f[t] < 4) {
            for (int third : {t, joker}) {
                if (third < 0 || !w[third])
                    continue;
                --w[third];
                ++f[t];
                Planner pung(h, w, f, joker, melds + 1, has_chow);
                if (1 + pung.combine(-1, 0, 3 - melds, 15).cost <= limit)
                    return true;
                ++w[third];
                --f[t];
            }
        }
        return false;
    }
    bool can_keep_set(int t, int limit) const {
        if (held[t] >= 2 && can_keep(t, {t, t}, limit))
            return true;
        if (t >= 27)
            return false;
        for (int a = std::max(t - t % 9, t - 2); a <= std::min(t, t - t % 9 + 6); ++a) {
            std::vector<int> support;
            for (int k = a; k < a + 3; ++k)
                if (k != t && held[k])
                    support.push_back(k);
            if (support.size() == 2 && can_keep(t, support, limit))
                return true;
        }
        return false;
    }
    // 0 fan, 1 pair, 2 set, 3 immediate win, 4 progress, 5 more outs,
    // 6 natural draw. The caller confirms actual wins with the table scorer.
    Counts classify(Mask &advances) {
        Counts pool;
        pool.fill(6);
        Counts options{};
        auto original = evaluate(-1);
        Best base = original.overall();
        advances = base.outs;
        for (int t = 0; t < 34; ++t)
            if (base.cost == 1 && (base.outs & bit(t)))
                pool[t] = 3;
        for (int drop = 0; drop < 34; ++drop) {
            int &count = drop == joker ? own_jokers : held[drop];
            if (!count)
                continue;
            --count;
            View v = evaluate(drop);
            Best shape = v.overall();
            for (int t = 0; t < 34; ++t) {
                if (drop == t || pool[t] == 3 || pool[t] == 0 || !(t == joker ? live_jokers : wall[t]))
                    continue;
                int d = shape.after(t);
                if (d > base.cost || d == never)
                    continue;
                int category = 6;
                if (v.potential(t) > original.potential())
                    category = 0;
                else if (d < base.cost)
                    category = 4;
                if (held[t] == 1 && t != joker)
                    options[t] |= 1;
                if (completes_set(t))
                    options[t] |= 2;
                pool[t] = std::min(pool[t], category);
            }
            ++count;
        }
        for (int t = 0; t < 34; ++t) {
            if (pool[t] == 0 || pool[t] == 3)
                continue;
            if ((options[t] & 1) && can_keep(t, {t}, base.cost))
                pool[t] = 1;
            else if ((options[t] & 2) && can_keep_set(t, base.cost))
                pool[t] = 2;
        }
        // Width is only used when every higher-priority pool is empty.
        for (int t = 0; t < 34; ++t)
            if (pool[t] < 5 && (t == joker ? live_jokers : wall[t]))
                return pool;
        if (base.cost == never)
            return pool;
        for (int t = 0; t < 34; ++t) {
            Counts h = held, w = wall;
            if (joker >= 0) {
                h[joker] = own_jokers;
                w[joker] = live_jokers;
            }
            if (!w[t])
                continue;
            --w[t];
            ++h[t];
            for (int drop = 0; drop < 34; ++drop) {
                if (drop == t || !h[drop])
                    continue;
                --h[drop];
                Planner sub(h, w, fixed, joker, melds, has_chow);
                Best post = sub.evaluate(-1).overall();
                ++h[drop];
                if (post.cost != base.cost)
                    continue;
                int delta = 0;
                for (int k = 0; k < 34; ++k)
                    delta += (int(bool(post.outs & bit(k))) - int(bool(base.outs & bit(k)))) * w[k];
                if (delta > 0) {
                    pool[t] = 5;
                    break;
                }
            }
        }
        return pool;
    }
};
} // namespace guided
