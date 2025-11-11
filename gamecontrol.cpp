#include "gamecontrol.h"

#include <algorithm>

GameControl::GameControl(const QString &roomId, QObject *parent)
    : QObject(parent), m_roomId(roomId) {}

GameControl::~GameControl() {}

bool GameControl::join(const QString &userId) {
    if (userId.isNull() || userId.isEmpty()) {
        return false; // 非法ID
    }
    if (std::find(m_playerIds.begin(), m_playerIds.end(), userId) != m_playerIds.end()) {
        return false; // 已在房间
    }
    if (isFull()) {
        return false; // 满员
    }
    m_playerIds.push_back(userId);
    emit playerJoined(userId);
    return true;
}

bool GameControl::leave(const QString &userId) {
    auto it = std::remove(m_playerIds.begin(), m_playerIds.end(), userId);
    if (it == m_playerIds.end()) {
        return false;
    }
    m_playerIds.erase(it, m_playerIds.end());
    emit playerLeft(userId);
    return true;
}

bool GameControl::canStartGame() const {
    return m_playerIds.size() == 4; // 简化：必须四人
}

bool GameControl::startGame() {
    if (!canStartGame()) return false;

    // 创建麻将游戏并绑定玩家顺序
    m_mahjongGame.reset(new MahjongGame());
    m_game = m_mahjongGame.staticCast<Game>();

    // 设置玩家到Game
    for (const QString &pid : m_playerIds) {
        m_game->addPlayer(pid);
    }

    const bool ok = m_game->start();
    if (ok) {
        emit gameStarted(m_roomId);
    }
    return ok;
}

void GameControl::endGame() {
    if (m_game) {
        m_game->end();
        emit gameEnded(m_roomId);
    }
}

bool GameControl::drawTile() {
    if (!m_mahjongGame) return false;
    return m_mahjongGame->drawTile();
}

bool GameControl::discardTile(int handIndex) {
    if (!m_mahjongGame) return false;
    return m_mahjongGame->discardTile(handIndex);
}
