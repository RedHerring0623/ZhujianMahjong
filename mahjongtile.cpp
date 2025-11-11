#include "mahjongtile.h"

QString MahjongTile::toString() const {
    switch (suit) {
    case TileSuit::Characters: return QString::number(rank) + QStringLiteral("万");
    case TileSuit::Bamboo:     return QString::number(rank) + QStringLiteral("条");
    case TileSuit::Dots:       return QString::number(rank) + QStringLiteral("筒");
    case TileSuit::Winds: {
        switch (rank) {
        case 1: return QStringLiteral("东");
        case 2: return QStringLiteral("南");
        case 3: return QStringLiteral("西");
        case 4: return QStringLiteral("北");
        default: return QStringLiteral("风?");
        }
    }
    case TileSuit::Dragons: {
        switch (rank) {
        case 1: return QStringLiteral("中");
        case 2: return QStringLiteral("发");
        case 3: return QStringLiteral("白");
        default: return QStringLiteral("龙?");
        }
    }
    }
    return QStringLiteral("?");
}
