#include "mahjonggame.h"

#include <algorithm>

MahjongGame::MahjongGame(QObject *parent)
    : Game(parent), m_wallIndex(0), m_dealerIndex(0) {
    // 初始化麻将算法引擎
    m_logic.initialize();
}

MahjongGame::~MahjongGame() {}

bool MahjongGame::start() {
    if (playerCount() != 4) {
        return false; // 必须四人
    }
    buildStandardWall();
    emit wallBuilt(static_cast<int>(m_wall.size()));

    shuffleWall();

    // 随机选择癞子牌
    selectLaiziTile();

    // 设置庄家（默认0）与初始轮次
    m_dealerIndex = 0;
    setCurrentPlayerIndex(m_dealerIndex);

    dealInitialHands(13, 1); // 庄家14张，其他13张
    sortAllHands();

    setState(GameState::Running);
    m_turnHasDrawn = true; // 庄家已持有14张，可直接出牌
    emit gameStarted();

    // 若庄家是机器人或自动流程，先自动摸牌（若需要）
    const QString dealerId = currentPlayerId();
    if (!dealerId.isEmpty()) {
        emit turnChanged(currentPlayerIndex(), dealerId);
    }
    return true;
}

void MahjongGame::selectLaiziTile() {
    // 从所有可能的牌中随机选择一张作为癞子
    // 可选范围：万1-9，筒1-9，条1-9（共27种）
    QVector<MahjongTile> possibleLaizi;
    
    // 添加所有数字牌
    for (int r = 1; r <= 9; ++r) {
        possibleLaizi.push_back({TileSuit::Characters, r}); // 万
        possibleLaizi.push_back({TileSuit::Dots, r});       // 筒
        possibleLaizi.push_back({TileSuit::Bamboo, r});     // 条
    }
    
    // 也可以选择风牌和箭牌
    for (int r = 1; r <= 4; ++r) {
        possibleLaizi.push_back({TileSuit::Winds, r});      // 东南西北
    }
    for (int r = 1; r <= 3; ++r) {
        possibleLaizi.push_back({TileSuit::Dragons, r});    // 中发白
    }
    
    // 随机选择
    int randomIndex = QRandomGenerator::global()->bounded(possibleLaizi.size());
    m_laiziTile = possibleLaizi[randomIndex];
    m_hasLaizi = true;
    
    // 通知算法引擎
    m_logic.setLaiziTile(m_laiziTile);
    
    emit laiziSelected(m_laiziTile);
}

void MahjongGame::buildStandardWall() {
    m_wall.clear();
    m_discards.clear();
    m_playerRivers.clear();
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
        m_playerRivers[pid].clear();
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

const QVector<Meld> &MahjongGame::meldsOf(const QString &userId) const {
    static const QVector<Meld> empty;
    auto it = m_melds.find(userId);
    if (it == m_melds.end()) return empty;
    return it.value();
}

const QVector<MahjongTile> &MahjongGame::riverOf(const QString &userId) const {
    static const QVector<MahjongTile> empty;
    auto it = m_playerRivers.find(userId);
    if (it == m_playerRivers.end()) return empty;
    return it.value();
}

MahjongTile MahjongGame::getLastDiscard() const {
    if (m_discards.isEmpty()) return {TileSuit::Characters, 0};
    return m_discards.last();
}

QString MahjongGame::getLastDiscardPlayer() const {
    return m_lastDiscardPlayer;
}

QString MahjongGame::getUpstreamPlayer(const QString &userId) const {
    const auto &players = playerIds();
    for (int i = 0; i < players.size(); ++i) {
        if (players[i] == userId) {
            int upstreamIndex = (i - 1 + players.size()) % players.size();
            return players[upstreamIndex];
        }
    }
    return QString();
}

int MahjongGame::countTileInHand(const QString &userId, const MahjongTile &tile) const {
    auto it = m_hands.find(userId);
    if (it == m_hands.end()) return 0;
    int count = 0;
    for (const auto &t : it.value()) {
        if (t == tile) ++count;
    }
    return count;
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

// ========== 副露判断 ==========

bool MahjongGame::canPeng(const QString &userId) const {
    if (m_discards.isEmpty()) return false;
    if (m_lastDiscardPlayer.isEmpty()) return false;
    MahjongTile lastTile = getLastDiscard();
    return countTileInHand(userId, lastTile) >= 2;
}

bool MahjongGame::canChi(const QString &userId) const {
    if (m_discards.isEmpty()) return false;
    // 只能吃上家的牌
    if (getUpstreamPlayer(userId) != getLastDiscardPlayer()) return false;
    
    MahjongTile lastTile = getLastDiscard();
    // 只能吃数字牌
    if (lastTile.suit != TileSuit::Characters && 
        lastTile.suit != TileSuit::Bamboo && 
        lastTile.suit != TileSuit::Dots) {
        return false;
    }
    
    auto it = m_hands.find(userId);
    if (it == m_hands.end()) return false;
    const auto &hand = it.value();
    
    // 检查三种吃法：低位（X,X+1,X+2）、中位（X-1,X,X+1）、高位（X-2,X-1,X）
    int rank = lastTile.rank;
    
    // 低位吃：需要 rank+1 和 rank+2
    bool canChiLow = (rank <= 7);
    if (canChiLow) {
        bool hasNext = false, hasNextNext = false;
        for (const auto &t : hand) {
            if (t.suit == lastTile.suit && t.rank == rank + 1) hasNext = true;
            if (t.suit == lastTile.suit && t.rank == rank + 2) hasNextNext = true;
        }
        if (hasNext && hasNextNext) return true;
    }
    
    // 中位吃：需要 rank-1 和 rank+1
    bool canChiMid = (rank >= 2 && rank <= 8);
    if (canChiMid) {
        bool hasPrev = false, hasNext = false;
        for (const auto &t : hand) {
            if (t.suit == lastTile.suit && t.rank == rank - 1) hasPrev = true;
            if (t.suit == lastTile.suit && t.rank == rank + 1) hasNext = true;
        }
        if (hasPrev && hasNext) return true;
    }
    
    // 高位吃：需要 rank-2 和 rank-1
    bool canChiHigh = (rank >= 3);
    if (canChiHigh) {
        bool hasPrevPrev = false, hasPrev = false;
        for (const auto &t : hand) {
            if (t.suit == lastTile.suit && t.rank == rank - 2) hasPrevPrev = true;
            if (t.suit == lastTile.suit && t.rank == rank - 1) hasPrev = true;
        }
        if (hasPrevPrev && hasPrev) return true;
    }
    
    return false;
}

bool MahjongGame::canMingGang(const QString &userId) const {
    if (m_discards.isEmpty()) return false;
    MahjongTile lastTile = getLastDiscard();
    return countTileInHand(userId, lastTile) >= 3;
}

bool MahjongGame::canAnGang(const QString &userId) const {
    auto it = m_hands.find(userId);
    if (it == m_hands.end()) return false;
    const auto &hand = it.value();
    for (int i = 0; i < hand.size(); ++i) {
        if (countTileInHand(userId, hand[i]) >= 4) return true;
    }
    return false;
}

bool MahjongGame::canJiaGang(const QString &userId) const {
    auto it = m_hands.find(userId);
    if (it == m_hands.end()) return false;
    auto meldIt = m_melds.find(userId);
    if (meldIt == m_melds.end()) return false;
    
    const auto &hand = it.value();
    const auto &melds = meldIt.value();
    
    // 检查是否有碰过的牌，且手中还有一张相同的
    for (const auto &meld : melds) {
        if (meld.type == MeldType::Peng && !meld.tiles.isEmpty()) {
            MahjongTile tile = meld.tiles[0];
            if (countTileInHand(userId, tile) >= 1) return true;
        }
    }
    return false;
}

// ========== 副露操作 ==========

void MahjongGame::removeLastDiscardFromRiver(const MahjongTile &tile) {
    if (m_lastDiscardPlayer.isEmpty()) return;
    auto &river = m_playerRivers[m_lastDiscardPlayer];
    for (int i = river.size() - 1; i >= 0; --i) {
        if (river[i] == tile) {
            river.removeAt(i);
            break;
        }
    }
}

bool MahjongGame::doPeng(const QString &userId) {
    if (!canPeng(userId)) return false;

    MahjongTile tile = m_discards.takeLast();
    QString sourcePlayer = m_lastDiscardPlayer;
    auto &hand = m_hands[userId];

    removeLastDiscardFromRiver(tile);

    // 从手牌中移除2张相同的牌
    int removed = 0;
    for (int i = hand.size() - 1; i >= 0 && removed < 2; --i) {
        if (hand[i] == tile) {
            hand.removeAt(i);
            ++removed;
        }
    }

    // 添加副露
    Meld meld;
    meld.type = MeldType::Peng;
    meld.tiles = {tile, tile, tile};
    meld.fromPlayer = sourcePlayer;
    m_melds[userId].push_back(meld);

    emit meldMade(userId, meld);
    sortHand(userId);

    // 碰牌后轮到该玩家出牌
    setCurrentPlayerById(userId);
    m_turnHasDrawn = true; // 视作已经拥有 14 张，可立即出牌
    m_lastDiscardPlayer.clear();
    emit turnChanged(currentPlayerIndex(), userId);
    return true;
}

bool MahjongGame::doChi(const QString &userId, int chiType) {
    if (!canChi(userId)) return false;

    MahjongTile tile = m_discards.takeLast();
    QString sourcePlayer = m_lastDiscardPlayer;
    auto &hand = m_hands[userId];

    removeLastDiscardFromRiver(tile);

    QVector<int> typePriority;
    typePriority.push_back(chiType);
    for (int t = 0; t < 3; ++t) {
        if (!typePriority.contains(t)) {
            typePriority.push_back(t);
        }
    }

    int selectedType = -1;
    QVector<int> removeIndices;
    QVector<MahjongTile> comboTiles;

    for (int type : typePriority) {
        QVector<MahjongTile> neededTiles;
        if (type == 0 && tile.rank <= 7) {
            neededTiles.append({tile.suit, tile.rank + 1});
            neededTiles.append({tile.suit, tile.rank + 2});
        } else if (type == 1 && tile.rank >= 2 && tile.rank <= 8) {
            neededTiles.append({tile.suit, tile.rank - 1});
            neededTiles.append({tile.suit, tile.rank + 1});
        } else if (type == 2 && tile.rank >= 3) {
            neededTiles.append({tile.suit, tile.rank - 2});
            neededTiles.append({tile.suit, tile.rank - 1});
        }

        if (neededTiles.size() != 2) {
            continue;
        }

        QVector<int> indices;
        QVector<MahjongTile> collected;
        bool allFound = true;

        for (const auto &needed : neededTiles) {
            bool found = false;
            for (int i = 0; i < hand.size(); ++i) {
                if (indices.contains(i)) continue;
                if (hand[i] == needed) {
                    indices.push_back(i);
                    collected.push_back(hand[i]);
                    found = true;
                    break;
                }
            }
            if (!found) {
                allFound = false;
                break;
            }
        }

        if (allFound) {
            selectedType = type;
            removeIndices = indices;
            comboTiles = collected;
            break;
        }
    }

    if (selectedType == -1) {
        m_discards.push_back(tile);
        m_lastDiscardPlayer = sourcePlayer;
        return false;
    }

    std::sort(removeIndices.begin(), removeIndices.end(), std::greater<int>());
    for (int idx : removeIndices) {
        hand.removeAt(idx);
    }

    QVector<MahjongTile> chiTiles = comboTiles;
    chiTiles.push_back(tile);
    std::sort(chiTiles.begin(), chiTiles.end(), [](const MahjongTile &a, const MahjongTile &b) {
        if (a.suit != b.suit) return static_cast<int>(a.suit) < static_cast<int>(b.suit);
        return a.rank < b.rank;
    });

    Meld meld;
    meld.type = MeldType::Chi;
    meld.tiles = chiTiles;
    meld.fromPlayer = sourcePlayer;
    m_melds[userId].push_back(meld);

    emit meldMade(userId, meld);
    sortHand(userId);

    setCurrentPlayerById(userId);
    m_turnHasDrawn = true;
    m_lastDiscardPlayer.clear();
    emit turnChanged(currentPlayerIndex(), userId);
    return true;
}

bool MahjongGame::doMingGang(const QString &userId) {
    if (!canMingGang(userId)) return false;
    
    MahjongTile tile = m_discards.takeLast();
    QString sourcePlayer = m_lastDiscardPlayer;
    auto &hand = m_hands[userId];
    
    // 从手牌中移除3张
    int removed = 0;
    for (int i = hand.size() - 1; i >= 0 && removed < 3; --i) {
        if (hand[i] == tile) {
            hand.removeAt(i);
            ++removed;
        }
    }
    
    Meld meld;
    meld.type = MeldType::MingGang;
    meld.tiles = {tile, tile, tile, tile};
    meld.fromPlayer = sourcePlayer;
    m_melds[userId].push_back(meld);
    
    emit meldMade(userId, meld);
    sortHand(userId);
    
    // 杠后需要补牌
    setCurrentPlayerById(userId);
    m_turnHasDrawn = false;
    drawTile(); // 自动摸一张
    return true;
}

bool MahjongGame::doAnGang(const QString &userId, int handIndex) {
    auto &hand = m_hands[userId];
    if (handIndex < 0 || handIndex >= hand.size()) return false;
    
    MahjongTile tile = hand[handIndex];
    if (countTileInHand(userId, tile) < 4) return false;
    
    // 从手牌中移除4张
    int removed = 0;
    for (int i = hand.size() - 1; i >= 0 && removed < 4; --i) {
        if (hand[i] == tile) {
            hand.removeAt(i);
            ++removed;
        }
    }
    
    Meld meld;
    meld.type = MeldType::AnGang;
    meld.tiles = {tile, tile, tile, tile};
    meld.fromPlayer = userId; // 暗杠来自自己
    m_melds[userId].push_back(meld);
    
    emit meldMade(userId, meld);
    sortHand(userId);
    
    // 杠后补牌
    setCurrentPlayerById(userId);
    drawTile();
    return true;
}

bool MahjongGame::doJiaGang(const QString &userId, int handIndex) {
    auto &hand = m_hands[userId];
    if (handIndex < 0 || handIndex >= hand.size()) return false;
    
    MahjongTile tile = hand[handIndex];
    auto &melds = m_melds[userId];
    
    // 找到对应的碰
    for (auto &meld : melds) {
        if (meld.type == MeldType::Peng && !meld.tiles.isEmpty() && meld.tiles[0] == tile) {
            // 升级为加杠
            meld.type = MeldType::JiaGang;
            meld.tiles.push_back(tile);
            
            // 从手牌中移除
            hand.removeAt(handIndex);
            
            emit meldMade(userId, meld);
            sortHand(userId);
            
            // 杠后补牌
            setCurrentPlayerById(userId);
            drawTile();
            return true;
        }
    }
    return false;
}

// ========== 胡牌判断 ==========

bool MahjongGame::canWin(const QString &userId) const {
    auto it = m_hands.find(userId);
    if (it == m_hands.end()) return false;
    return m_logic.isHu(it.value());
}

bool MahjongGame::canWinByDiscard(const QString &userId) const {
    if (m_discards.isEmpty()) return false;
    auto it = m_hands.find(userId);
    if (it == m_hands.end()) return false;
    
    // 临时添加最后打出的牌来判断是否能胡
    QVector<MahjongTile> testHand = it.value();
    testHand.push_back(getLastDiscard());
    return m_logic.isHu(testHand);
}

bool MahjongGame::doWin(const QString &userId) {
    if (!canWin(userId)) return false;
    
    bool isMenQing = m_melds[userId].isEmpty(); // 没有副露
    bool isZiMo = true;
    
    auto result = calculateFans(userId, isMenQing, isZiMo);
    emit playerWon(userId, QString(), result);
    
    setState(GameState::Finished);
    return true;
}

bool MahjongGame::doWinByDiscard(const QString &userId) {
    if (!canWinByDiscard(userId)) return false;
    
    // 将最后打出的牌加入手牌
    MahjongTile tile = m_discards.takeLast();
    m_hands[userId].push_back(tile);
    
    bool isMenQing = m_melds[userId].isEmpty();
    bool isZiMo = false;
    
    auto result = calculateFans(userId, isMenQing, isZiMo);
    emit playerWon(userId, m_lastDiscardPlayer, result);
    
    setState(GameState::Finished);
    return true;
}

bool MahjongGame::isTing(const QString &userId) const {
    auto it = m_hands.find(userId);
    if (it == m_hands.end()) return false;
    return m_logic.isTing(it.value());
}

QVector<MahjongTile> MahjongGame::getTingCards(const QString &userId) const {
    auto it = m_hands.find(userId);
    if (it == m_hands.end()) return {};
    return m_logic.getTingCards(it.value());
}

MahjongLogic::FanResult MahjongGame::calculateFans(const QString &userId, bool isMenQing, bool isZiMo) const {
    auto it = m_hands.find(userId);
    if (it == m_hands.end()) return {};
    
    auto result = m_logic.calculateFans(it.value());
    
    // 添加门清番
    if (isMenQing) {
        result.extraFans.push_back(ExtraFan::MenQing);
        result.totalScore += MahjongLogic::extraFanScore(ExtraFan::MenQing);
    }
    
    // 添加自摸番
    if (isZiMo) {
        result.extraFans.push_back(ExtraFan::ZiMo);
        result.totalScore += MahjongLogic::extraFanScore(ExtraFan::ZiMo);
    }
    
    // 计算根（暗杠）
    auto meldIt = m_melds.find(userId);
    if (meldIt != m_melds.end()) {
        int genCount = 0;
        for (const auto &meld : meldIt.value()) {
            if (meld.type == MeldType::AnGang || meld.type == MeldType::JiaGang) {
                ++genCount;
            }
        }
        for (int i = 0; i < genCount; ++i) {
            result.extraFans.push_back(ExtraFan::Gen);
            result.totalScore += MahjongLogic::extraFanScore(ExtraFan::Gen);
        }
    }
    
    return result;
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

    // 抓牌后立即判断可操作
    emit turnChanged(currentPlayerIndex(), pid);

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
    m_playerRivers[pid].push_back(tile);
    m_lastDiscardPlayer = pid; // 记录打牌的玩家

    emit tileDiscarded(pid, tile);

    // 回合结束，重置摸牌标记并轮到下一位
    m_turnHasDrawn = false;
    m_lastDiscardPlayer = pid;
    if (advanceTurn()) {
        drawTile();
    }
    return true;
}
