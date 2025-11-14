#ifndef MAHJONGGAME_H
#define MAHJONGGAME_H

#include "game.h"
#include "mahjongtile.h"
#include "mahjonglogic.h"

#include <QHash>
#include <QVector>
#include <QRandomGenerator>

// 副露类型
enum class MeldType {
    Peng,       // 碰（3张相同）
    Chi,        // 吃（顺子）
    MingGang,   // 明杠（碰别人的牌杠）
    AnGang,     // 暗杠（自己手中4张）
    JiaGang     // 加杠（在已碰的基础上再杠）
};

// 副露组合
struct Meld {
    MeldType type;
    QVector<MahjongTile> tiles;
    QString fromPlayer; // 哪个玩家打出的牌（吃、碰、明杠时有效）
};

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

    // 副露操作
    bool canPeng(const QString &userId) const; // 是否可以碰最后打出的牌
    bool canChi(const QString &userId) const;  // 是否可以吃最后打出的牌（仅上家）
    bool canMingGang(const QString &userId) const; // 是否可以明杠最后打出的牌
    bool canAnGang(const QString &userId) const; // 是否可以暗杠
    bool canJiaGang(const QString &userId) const; // 是否可以加杠
    
    bool doPeng(const QString &userId); // 执行碰牌
    bool doChi(const QString &userId, int chiType); // 执行吃牌（chiType: 0=低位, 1=中位, 2=高位）
    bool doMingGang(const QString &userId); // 执行明杠
    bool doAnGang(const QString &userId, int handIndex); // 执行暗杠
    bool doJiaGang(const QString &userId, int handIndex); // 执行加杠

    // 胡牌操作
    bool canWin(const QString &userId) const; // 胡牌判断（自摸）
    bool canWinByDiscard(const QString &userId) const; // 胡牌判断（点炮）
    bool doWin(const QString &userId); // 执行胡牌（自摸）
    bool doWinByDiscard(const QString &userId); // 执行胡牌（点炮）

    // 规则辅助
    bool isTing(const QString &userId) const; // 听牌判断
    QVector<MahjongTile> getTingCards(const QString &userId) const; // 获取听牌列表
    MahjongLogic::FanResult calculateFans(const QString &userId, bool isMenQing, bool isZiMo) const; // 计算番数

    void removeLastDiscardFromRiver(const MahjongTile &tile);
    QString lastDiscardPlayer() const { return m_lastDiscardPlayer; }

    // 访问接口
    const QVector<MahjongTile> &wall() const { return m_wall; }
    const QVector<MahjongTile> &discards() const { return m_discards; }
    const QVector<MahjongTile> &handOf(const QString &userId) const;
    const QVector<Meld> &meldsOf(const QString &userId) const;
    const QVector<MahjongTile> &riverOf(const QString &userId) const;
    MahjongTile getLaiziTile() const { return m_laiziTile; }
    bool hasLaizi() const { return m_hasLaizi; }
    MahjongTile getLastDiscard() const;

signals:
    void wallBuilt(int tileCount);
    void tileDrawn(const QString &userId, const MahjongTile &tile);
    void tileDiscarded(const QString &userId, const MahjongTile &tile);
    void laiziSelected(const MahjongTile &tile);
    void meldMade(const QString &userId, const Meld &meld);
    void playerWon(const QString &winnerId, const QString &loserId, const MahjongLogic::FanResult &result);

protected:
    void buildStandardWall(); // 136张（不含花牌）
    void shuffleWall(quint32 seed = QRandomGenerator::global()->generate());
    void dealInitialHands(int tilesPerPlayer = 13, int dealerExtra = 1);
    void selectLaiziTile(); // 随机选择癞子牌

    // 手牌排序
    void sortHand(const QString &userId);
    void sortAllHands();
    static int suitOrder(TileSuit suit);

private:
    // 辅助函数
    int countTileInHand(const QString &userId, const MahjongTile &tile) const;
    QString getLastDiscardPlayer() const;
    QString getUpstreamPlayer(const QString &userId) const; // 获取上家
    
    QVector<MahjongTile> m_wall; // 牌墙
    QVector<MahjongTile> m_discards; // 弃牌堆（全局顺序）
    QHash<QString, QVector<MahjongTile>> m_playerRivers; // 玩家牌河
    QHash<QString, QVector<MahjongTile>> m_hands; // 玩家手牌
    QHash<QString, QVector<Meld>> m_melds; // 玩家副露
    int m_wallIndex; // 下一张摸牌位置
    int m_dealerIndex; // 庄家索引
    bool m_turnHasDrawn { false }; // 本回合是否已摸牌（弃牌前必须摸）
    QString m_lastDiscardPlayer; // 最后打牌的玩家
    
    MahjongLogic m_logic; // 麻将算法引擎
    MahjongTile m_laiziTile; // 癞子牌
    bool m_hasLaizi { false }; // 是否有癞子
};

#endif // MAHJONGGAME_H
