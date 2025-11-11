#ifndef MAHJONGTILE_H
#define MAHJONGTILE_H

#include <QString>

enum class TileSuit {
    Characters, // 万
    Bamboo,     // 条
    Dots,       // 筒
    Winds,      // 东南西北
    Dragons     // 中发白
};

struct MahjongTile {
    TileSuit suit;
    int rank; // 1-9 for suits; 1-4 for winds; 1-3 for dragons

    QString toString() const;

    bool operator==(const MahjongTile &other) const {
        return suit == other.suit && rank == other.rank;
    }
    
    bool operator!=(const MahjongTile &other) const {
        return !(*this == other);
    }
};

#endif // MAHJONGTILE_H
