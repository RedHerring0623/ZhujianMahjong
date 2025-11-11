#include "mahjonggame.h"

#include <algorithm>

MahjongGame::MahjongGame(QObject *parent)
    : Game(parent), m_wallIndex(0), m_dealerIndex(0) {}

MahjongGame::~MahjongGame() {}

bool MahjongGame::start() {
    if (playerCount() != 4) {
        return false; // 必须四人
    }
    buildStandardWall();
    emit wallBuilt(static_cast<int>(m_wall.size()));

    shuffleWall();

    // 设置庄家（默认0）与初始轮次
    m_dealerIndex = 0;
    setCurrentPlayerIndex(m_dealerIndex);

    dealInitialHands(13, 1); // 庄家14张，其他13张
    sortAllHands();

    setState(GameState::Running);
    m_turnHasDrawn = false; // 庄家可直接出牌（14张），其余需先摸
    emit gameStarted();
    return true;
}

void MahjongGame::buildStandardWall() {
    m_wall.clear();
    m_discards.clear();
    m_hands.clear();
    m_wallIndex = 0;

    // 三色 1-9 每色4张 => 108
    for (int r = 1; r <= 9; ++r) {
        for (int k = 0; k < 4; ++k) {
            m_wall.push_back({TileSuit::Characters, r});
            m_wall.push_back({TileSuit::Bamboo, r});
            m_wall.push_back({TileSuit::Dots, r});
        }
    }
    // 风牌 东南西北 每种4张 => 16
    for (int r = 1; r <= 4; ++r) {
        for (int k = 0; k < 4; ++k) {
            m_wall.push_back({TileSuit::Winds, r});
        }
    }
    // 三元牌 中发白 每种4张 => 12
    for (int r = 1; r <= 3; ++r) {
        for (int k = 0; k < 4; ++k) {
            m_wall.push_back({TileSuit::Dragons, r});
        }
    }
}

void MahjongGame::shuffleWall(quint32 seed) {
    std::shuffle(m_wall.begin(), m_wall.end(), std::mt19937(seed));
}

void MahjongGame::dealInitialHands(int tilesPerPlayer, int dealerExtra) {
    // 初始化手牌容器
    for (const QString &pid : playerIds()) {
        m_hands[pid] = {};
        m_hands[pid].reserve(tilesPerPlayer + (pid == playerIds()[m_dealerIndex] ? dealerExtra : 0));
    }

    // 轮流抓牌发到手牌
    const int totalRounds = tilesPerPlayer;
    for (int round = 0; round < totalRounds; ++round) {
        for (int i = 0; i < playerIds().size(); ++i) {
            if (m_wallIndex >= m_wall.size()) return; // 防御
            const QString &pid = playerIds()[i];
            m_hands[pid].push_back(m_wall[m_wallIndex++]);
        }
    }
    // 庄家额外一张
    if (dealerExtra > 0) {
        const QString &dealerId = playerIds()[m_dealerIndex];
        for (int extra = 0; extra < dealerExtra && m_wallIndex < m_wall.size(); ++extra) {
            m_hands[dealerId].push_back(m_wall[m_wallIndex++]);
        }
    }
}

const QVector<MahjongTile> &MahjongGame::handOf(const QString &userId) const {
    static const QVector<MahjongTile> empty;
    auto it = m_hands.find(userId);
    if (it == m_hands.end()) return empty;
    return it.value();
}

int MahjongGame::suitOrder(TileSuit suit) {
    switch (suit) {
    case TileSuit::Characters: return 0; // 万
    case TileSuit::Bamboo:     return 1; // 条
    case TileSuit::Dots:       return 2; // 筒
    case TileSuit::Winds:      return 3; // 东南西北
    case TileSuit::Dragons:    return 4; // 中发白
    }
    return 5;
}

void MahjongGame::sortHand(const QString &userId) {
    auto it = m_hands.find(userId);
    if (it == m_hands.end()) return;
    auto &hand = it.value();
    std::sort(hand.begin(), hand.end(), [](const MahjongTile &a, const MahjongTile &b) {
        const int ao = suitOrder(a.suit);
        const int bo = suitOrder(b.suit);
        if (ao != bo) return ao < bo;
        return a.rank < b.rank;
    });
}

void MahjongGame::sortAllHands() {
    for (const QString &pid : playerIds()) {
        sortHand(pid);
    }
}

bool MahjongGame::canConcealedKong(const QString &userId) const {
    auto it = m_hands.find(userId);
    if (it == m_hands.end()) return false;
    const auto &hand = it.value();
    // 简化：检查有无四张相同的牌
    for (int i = 0; i < hand.size(); ++i) {
        int count = 1;
        for (int j = i + 1; j < hand.size(); ++j) {
            if (hand[i] == hand[j]) ++count;
        }
        if (count >= 4) return true;
    }
    return false;
}

bool MahjongGame::canWin(const QString &userId) const {
    // 占位：后续实现胡牌判定，这里先返回 false
    Q_UNUSED(userId);
    return false;
}

bool MahjongGame::drawTile() {
    if (state() != GameState::Running) return false;
    if (m_wallIndex >= m_wall.size()) return false;

    const QString pid = currentPlayerId();
    MahjongTile tile = m_wall[m_wallIndex++];
    m_hands[pid].push_back(tile);
    sortHand(pid);
    m_turnHasDrawn = true;
    emit tileDrawn(pid, tile);
    return true;
}

bool MahjongGame::discardTile(int handIndex) {
    if (state() != GameState::Running) return false;
    const QString pid = currentPlayerId();
    auto &hand = m_hands[pid];
    if (handIndex < 0 || handIndex >= hand.size()) return false;

    // 规则：若非开局庄家，应先摸牌再出牌（简化：要求本回合已摸或手牌张数为14）
    const bool hasFourteen = (hand.size() % 3 == 2);
    if (!m_turnHasDrawn && !hasFourteen) {
        return false;
    }

    MahjongTile tile = hand[handIndex];
    hand.erase(hand.begin() + handIndex);
    m_discards.push_back(tile);

    emit tileDiscarded(pid, tile);

    // 回合结束，重置摸牌标记并轮到下一位
    m_turnHasDrawn = false;
    advanceTurn();
    return true;
}
