#ifndef MAHJONGGAME_H
#define MAHJONGGAME_H

#include "game.h"
#include "mahjongtile.h"

#include <QHash>
#include <QVector>
#include <QRandomGenerator>

class MahjongGame : public Game {
    Q_OBJECT
public:
    explicit MahjongGame(QObject *parent = nullptr);
    ~MahjongGame() override;

    QString gameType() const override { return QStringLiteral("Mahjong"); }

    bool start() override; // 初始化、洗牌、发牌

    // 基本操作
    bool drawTile(); // 当前玩家摸一张
    bool discardTile(int handIndex); // 当前玩家弃一张（需先摸牌）

    // 规则辅助（占位实现，后续可完善）
    bool canConcealedKong(const QString &userId) const; // 暗杠（四张相同）
    bool canWin(const QString &userId) const; // 胡牌（占位：返回false）

    // 访问接口
    const QVector<MahjongTile> &wall() const { return m_wall; }
    const QVector<MahjongTile> &discards() const { return m_discards; }
    const QVector<MahjongTile> &handOf(const QString &userId) const;

signals:
    void wallBuilt(int tileCount);
    void tileDrawn(const QString &userId, const MahjongTile &tile);
    void tileDiscarded(const QString &userId, const MahjongTile &tile);

protected:
    void buildStandardWall(); // 136张（不含花牌）
    void shuffleWall(quint32 seed = QRandomGenerator::global()->generate());
    void dealInitialHands(int tilesPerPlayer = 13, int dealerExtra = 1);

    // 手牌排序
    void sortHand(const QString &userId);
    void sortAllHands();
    static int suitOrder(TileSuit suit);

private:
    QVector<MahjongTile> m_wall; // 牌墙
    QVector<MahjongTile> m_discards; // 弃牌堆
    QHash<QString, QVector<MahjongTile>> m_hands; // 玩家手牌
    int m_wallIndex; // 下一张摸牌位置
    int m_dealerIndex; // 庄家索引
    bool m_turnHasDrawn { false }; // 本回合是否已摸牌（弃牌前必须摸）
};

#endif // MAHJONGGAME_H
