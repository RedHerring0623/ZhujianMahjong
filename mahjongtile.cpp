#include "mahjongtile.h"

QString MahjongTile::toString() const {
    switch (suit) {
    case TileSuit::Characters: return QString::number(rank) + QString::fromUtf8("\xe4\xb8\x87");
    case TileSuit::Bamboo:     return QString::number(rank) + QString::fromUtf8("\xe6\x9d\xa1");
    case TileSuit::Dots:       return QString::number(rank) + QString::fromUtf8("\xe7\xad\x92");
    case TileSuit::Winds: {
        switch (rank) {
        case 1: return QString::fromUtf8("\xe4\xb8\x9c");
        case 2: return QString::fromUtf8("\xe5\x8d\x97");
        case 3: return QString::fromUtf8("\xe8\xa5\xbf");
        case 4: return QString::fromUtf8("\xe5\x8c\x97");
        default: return QString::fromUtf8("\xe9\xa3\x8e?");
        }
    }
    case TileSuit::Dragons: {
        switch (rank) {
        case 1: return QString::fromUtf8("\xe4\xb8\xad");
        case 2: return QString::fromUtf8("\xe5\x8f\x91");
        case 3: return QString::fromUtf8("\xe7\x99\xbd");
        default: return QString::fromUtf8("\xe9\xbe\x99?");
        }
    }
    }
    return QString::fromUtf8("?");
}
