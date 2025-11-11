#include "game.h"

#include <algorithm>

Game::Game(QObject *parent)
    : QObject(parent), m_state(GameState::Waiting), m_currentPlayerIndex(-1) {}

Game::~Game() {}

bool Game::addPlayer(const QString &userId) {
    if (m_state != GameState::Waiting) return false;
    if (m_playerIds.contains(userId)) return false;
    m_playerIds.push_back(userId);
    return true;
}

bool Game::removePlayer(const QString &userId) {
    if (m_state != GameState::Waiting) return false;
    auto it = std::remove(m_playerIds.begin(), m_playerIds.end(), userId);
    if (it == m_playerIds.end()) return false;
    m_playerIds.erase(it, m_playerIds.end());
    if (m_currentPlayerIndex >= m_playerIds.size()) {
        m_currentPlayerIndex = m_playerIds.isEmpty() ? -1 : 0;
    }
    return true;
}

QString Game::currentPlayerId() const {
    if (m_currentPlayerIndex < 0 || m_currentPlayerIndex >= m_playerIds.size()) return QString();
    return m_playerIds[m_currentPlayerIndex];
}

void Game::end() {
    setState(GameState::Finished);
    emit gameFinished();
}

void Game::setState(GameState newState) {
    if (m_state == newState) return;
    m_state = newState;
    emit stateChanged(m_state);
}

void Game::setPlayers(const QVector<QString> &players) {
    m_playerIds = players;
}

void Game::setCurrentPlayerIndex(int index) {
    if (index < 0 || index >= m_playerIds.size()) return;
    m_currentPlayerIndex = index;
    emit turnChanged(m_currentPlayerIndex, currentPlayerId());
}

bool Game::advanceTurn() {
    if (m_playerIds.isEmpty()) return false;
    if (m_currentPlayerIndex < 0) {
        setCurrentPlayerIndex(0);
        return true;
    }
    int next = (m_currentPlayerIndex + 1) % m_playerIds.size();
    setCurrentPlayerIndex(next);
    return true;
}

void Game::setCurrentPlayerById(const QString &userId) {
    int idx = m_playerIds.indexOf(userId);
    if (idx >= 0) {
        setCurrentPlayerIndex(idx);
    }
}
