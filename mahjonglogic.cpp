#include "mahjonglogic.h"
#include <algorithm>

// 特征值映射表定义
const Eigen MahjongLogic::EIGEN_MAP[10] = {
    0x0000000000LL,
    0x1000000001LL,
    0x1000000010LL,
    0x1000000100LL,
    0x1000001000LL,
    0x1000010000LL,
    0x1000100000LL,
    0x1001000000LL,
    0x1010000000LL,
    0x1100000000LL
};

const Eigen MahjongLogic::SHIFT_MAP[10] = {
    0, 0, 4, 8, 12, 16, 20, 24, 28, 32
};

const Eigen MahjongLogic::KEZI_ARR[10] = {
    0,
    0x3000000003LL,
    0x3000000030LL,
    0x3000000300LL,
    0x3000003000LL,
    0x3000030000LL,
    0x3000300000LL,
    0x3003000000LL,
    0x3030000000LL,
    0x3300000000LL
};

const Eigen MahjongLogic::SHUNZI_ARR[8] = {
    0,
    0x3000000111LL,
    0x3000001110LL,
    0x3000011100LL,
    0x3000111000LL,
    0x3001110000LL,
    0x3011100000LL,
    0x3111000000LL
};

const Eigen MahjongLogic::EYES_ARR[10] = {
    0,
    0x2000000002LL,
    0x2000000020LL,
    0x2000000200LL,
    0x2000002000LL,
    0x2000020000LL,
    0x2000200000LL,
    0x2002000000LL,
    0x2020000000LL,
    0x2200000000LL
};

MahjongLogic::MahjongLogic() : m_hasLaizi(false) {
    m_laiziTile.suit = TileSuit::Characters;
    m_laiziTile.rank = 0;
}

MahjongLogic::~MahjongLogic() {
}

void MahjongLogic::initialize() {
    generateHuMap();
}

void MahjongLogic::setLaiziTile(const MahjongTile &tile) {
    m_laiziTile = tile;
    m_hasLaizi = true;
}

bool MahjongLogic::isLaizi(const MahjongTile &tile) const {
    if (!m_hasLaizi) return false;
    return tile.suit == m_laiziTile.suit && tile.rank == m_laiziTile.rank;
}

// ========== 工具函数 ==========

int MahjongLogic::cardToInt(const MahjongTile &tile) {
    int color = 0;
    switch (tile.suit) {
        case TileSuit::Characters: color = 0; break;
        case TileSuit::Dots:       color = 1; break;
        case TileSuit::Bamboo:     color = 2; break;
        case TileSuit::Winds:      color = 3; break;
        case TileSuit::Dragons:    color = 4; break;
    }
    return (color << 4) | tile.rank;
}

MahjongTile MahjongLogic::intToCard(int card) {
    MahjongTile tile;
    tile.rank = card & 0x0F;
    int color = (card >> 4) & 0x0F;
    switch (color) {
        case 0: tile.suit = TileSuit::Characters; break;
        case 1: tile.suit = TileSuit::Dots; break;
        case 2: tile.suit = TileSuit::Bamboo; break;
        case 3: tile.suit = TileSuit::Winds; break;
        case 4: tile.suit = TileSuit::Dragons; break;
    }
    return tile;
}

int MahjongLogic::getCardNum(int card) {
    return card & 0x0F;
}

int MahjongLogic::getCardColor(int card) {
    return (card >> 4) & 0x0F;
}

int MahjongLogic::makeCard(int color, int num) {
    return (color << 4) | num;
}

int MahjongLogic::getEigenCardCount(Eigen eigen) {
    return (int)(eigen >> 36);
}

int MahjongLogic::getNumCardCount(Eigen eigen, int num) {
    return (int)((eigen >> SHIFT_MAP[num]) & 0x0F);
}

bool MahjongLogic::isEigenInclude(Eigen eigen, Eigen deigen) {
    return eigen >= deigen && ((eigen - deigen) & 0x888888888LL) == 0;
}

// ========== 矩阵操作 ==========

MahjongLogic::Matrix MahjongLogic::cardsToMatrix(const QVector<MahjongTile> &cards) const {
    Matrix m;
    for (int i = 0; i < 5; ++i) m.colors[i] = 0;
    m.laiziCount = 0;
    m.cardCount = 0;

    for (const auto &tile : cards) {
        int card = cardToInt(tile);
        matrixAddCard(m, card);
        // 如果是癞子，增加癞子计数
        if (isLaizi(tile)) {
            m.laiziCount++;
        }
    }
    return m;
}

void MahjongLogic::matrixAddCard(Matrix &m, int card) const {
    int num = getCardNum(card);
    int color = getCardColor(card);
    if (color >= 0 && color < 5 && num > 0) {
        m.colors[color] += EIGEN_MAP[num];
    }
    m.cardCount += 1;
}

void MahjongLogic::matrixRemoveCard(Matrix &m, int card) const {
    int num = getCardNum(card);
    int color = getCardColor(card);
    if (color >= 0 && color < 5 && num > 0) {
        if (!isEigenInclude(m.colors[color], EIGEN_MAP[num])) {
            return; // 手牌中不包含该牌
        }
        m.colors[color] -= EIGEN_MAP[num];
    }
    m.cardCount -= 1;
}

// ========== 核心判断 ==========

bool MahjongLogic::isHu(const QVector<MahjongTile> &handCards) const {
    Matrix m = cardsToMatrix(handCards);
    return isHuMatrix(m);
}

bool MahjongLogic::isHuMatrix(const Matrix &m) const {
    if (m.cardCount % 3 != 2) return false;
    
    // 七对判断
    if (isQiDui(m)) return true;
    
    return matchShape(m, 0);
}

bool MahjongLogic::isTing(const QVector<MahjongTile> &handCards) const {
    Matrix m = cardsToMatrix(handCards);
    return isTingMatrix(m);
}

bool MahjongLogic::isTingMatrix(const Matrix &m) const {
    if (m.cardCount % 3 != 1) return false;
    
    // 七对听牌判断
    if (isTingQiDui(m)) return true;
    
    return matchShape(m, 1);
}

QVector<MahjongTile> MahjongLogic::getTingCards(const QVector<MahjongTile> &handCards) const {
    QVector<MahjongTile> tingCards;
    Matrix m = cardsToMatrix(handCards);
    
    if (m.cardCount % 3 != 1) return tingCards;
    
    // 七对听牌
    QVector<int> qiduiTing = getTingQiDuiCard(m);
    for (int card : qiduiTing) {
        tingCards.push_back(intToCard(card));
    }
    
    // 普通听牌（遍历所有可能的牌）
    QVector<int> colors = {0, 1, 2, 3, 4};
    QVector<int> maxNums = {9, 9, 9, 4, 3};
    
    for (int i = 0; i < colors.size(); ++i) {
        int color = colors[i];
        for (int num = 1; num <= maxNums[i]; ++num) {
            int card = makeCard(color, num);
            Matrix testM = m;
            matrixAddCard(testM, card);
            if (isHuMatrix(testM)) {
                MahjongTile tile = intToCard(card);
                if (!tingCards.contains(tile)) {
                    tingCards.push_back(tile);
                }
            }
        }
    }
    
    return tingCards;
}

bool MahjongLogic::matchShape(const Matrix &m, int maxLack) const {
    int count2 = 0;  // 将的个数
    int totalNeed = 0;
    
    QVector<int> validColors = {0, 1, 2};  // 万、筒、条
    
    for (int color : validColors) {
        Eigen colorEigen = m.colors[color];
        if (colorEigen == 0) continue;
        
        int colorCardCount = getEigenCardCount(colorEigen);
        int colorNeed = isEigenMatch(colorEigen);
        
        if (colorNeed == 99) return false;
        
        totalNeed += colorNeed;
        int totalLack = totalNeed - m.laiziCount;
        
        if (totalLack > maxLack) return false;
        
        if ((colorCardCount + colorNeed) % 3 == 2) {
            count2 += 1;
        }
        
        if (totalLack > maxLack + 1 - count2) {
            return false;
        }
    }
    
    return true;
}

int MahjongLogic::isEigenMatch(Eigen eigen) const {
    auto it = m_huMap.find(eigen);
    if (it != m_huMap.end()) {
        return it.value();
    }
    return 99;  // 不在表中
}

// ========== 七对判断 ==========

bool MahjongLogic::isQiDui(const Matrix &m) const {
    if (m.cardCount != 14) return false;
    
    if (m.laiziCount == 0) {
        QVector<int> validColors = {0, 1, 2};
        for (int color : validColors) {
            Eigen colorEigen = m.colors[color];
            if ((colorEigen & 0x111111111LL) != 0) {
                return false;
            }
        }
    } else {
        return matchQiDuiShape(m, 0);
    }
    
    return true;
}

bool MahjongLogic::isTingQiDui(const Matrix &m) const {
    if (m.cardCount != 13) return false;
    return matchQiDuiShape(m, 1);
}

bool MahjongLogic::matchQiDuiShape(const Matrix &m, int maxLack) const {
    int totalNeed = 0;
    QVector<int> validColors = {0, 1, 2};
    
    for (int color : validColors) {
        for (int num = 1; num <= 9; ++num) {
            totalNeed += getNumCardCount(m.colors[color], num) & 0x1;
        }
    }
    
    if (totalNeed - m.laiziCount > maxLack) {
        return false;
    }
    
    return true;
}

QVector<int> MahjongLogic::getTingQiDuiCard(const Matrix &m) const {
    QVector<int> tingCards;
    if (m.cardCount != 13) return tingCards;
    
    if (m.laiziCount == 0) {
        int possibleColor = -1;
        int possibleNum = 0;
        
        QVector<int> validColors = {0, 1, 2};
        for (int color : validColors) {
            Eigen colorEigen = m.colors[color];
            if (colorEigen == 0) continue;
            
            Eigen bitandRes = colorEigen & 0x111111111LL;
            if (bitandRes != 0) {
                if (possibleColor != -1) return tingCards;  // 有多个单牌
                
                // 检查是否只有一个单牌
                if ((bitandRes & (bitandRes - 1)) == 0) {
                    // 找出是哪张牌
                    for (int num = 1; num <= 9; ++num) {
                        if (getNumCardCount(colorEigen, num) & 0x1) {
                            possibleColor = color;
                            possibleNum = num;
                            break;
                        }
                    }
                } else {
                    return tingCards;
                }
            }
        }
        
        if (possibleColor != -1) {
            tingCards.push_back(makeCard(possibleColor, possibleNum));
        }
    } else {
        if (isTingQiDui(m)) {
            QVector<int> validColors = {0, 1, 2};
            for (int color : validColors) {
                for (int num = 1; num <= 9; ++num) {
                    if ((getNumCardCount(m.colors[color], num) & 0x1) == 1) {
                        tingCards.push_back(makeCard(color, num));
                    }
                }
            }
        }
    }
    
    return tingCards;
}

// ========== 番型判断 ==========

MahjongLogic::FanResult MahjongLogic::calculateFans(const QVector<MahjongTile> &handCards) const {
    FanResult result;
    result.mainFan = MainFan::PingHu;
    result.totalScore = 0;
    
    Matrix m = cardsToMatrix(handCards);
    
    int qingyiseColor = -1;
    bool qingyise = isQingYiSe(m, qingyiseColor);
    bool qidui = isQiDui(m);
    int genCount = getGenCount(m);
    bool daiyaojiu = isDaiYaoJiu(m);
    bool pengpenghu = isPengPengHu(m);
    bool lianqidui = isLianQiDui(m);
    
    // 判断主番
    if (lianqidui) {
        result.mainFan = MainFan::LianQiDui;
    } else if (qingyise && qidui && genCount > 0) {
        result.mainFan = MainFan::QingLongQiDui;
    } else if (qingyise && daiyaojiu) {
        result.mainFan = MainFan::QingYaoJiu;
    } else if (qingyise && qidui) {
        result.mainFan = MainFan::QingQiDui;
    } else if (qidui && genCount > 0) {
        result.mainFan = MainFan::LongQiDui;
    } else if (pengpenghu && qingyise) {
        result.mainFan = MainFan::QingDui;
    } else if (qidui) {
        result.mainFan = MainFan::QiDui;
    } else if (qingyise) {
        result.mainFan = MainFan::QingYiSe;
    } else if (pengpenghu) {
        result.mainFan = MainFan::PengPengHu;
    }
    
    // 额外番
    if (daiyaojiu && !qingyise) {
        result.extraFans.push_back(ExtraFan::DaiYaoJiu);
    }
    
    if (genCount > 0) {
        for (int i = 0; i < genCount; ++i) {
            result.extraFans.push_back(ExtraFan::Gen);
        }
    }
    
    // 计算总分
    result.totalScore = mainFanScore(result.mainFan);
    for (auto fan : result.extraFans) {
        result.totalScore += extraFanScore(fan);
    }
    
    return result;
}

bool MahjongLogic::isQingYiSe(const Matrix &m, int &outColor) const {
    int colorCount = 0;
    outColor = -1;
    
    for (int color = 0; color < 3; ++color) {
        if (m.colors[color] != 0) {
            colorCount++;
            outColor = color;
        }
    }
    
    return colorCount == 1;
}

bool MahjongLogic::isPengPengHu(const Matrix &m) const {
    return withoutShunzi(m);
}

bool MahjongLogic::withoutShunzi(const Matrix &m) const {
    int countKezi = 0;
    int countJiang = 0;
    int countN = (m.cardCount - 2) / 3;
    
    QVector<int> validColors = {0, 1, 2};
    for (int color : validColors) {
        for (int num = 1; num <= 9; ++num) {
            int count = getNumCardCount(m.colors[color], num);
            if (count == 3 || count == 4) countKezi++;
            else if (count == 2) countJiang++;
        }
    }
    
    return countJiang == 1 && countN == countKezi;
}

bool MahjongLogic::isDaiYaoJiu(const Matrix &m) const {
    QVector<int> validColors = {0, 1, 2};
    for (int color : validColors) {
        Eigen colorEigen = m.colors[color];
        if (colorEigen == 0) continue;
        
        // 检查是否有1或9
        if (getNumCardCount(colorEigen, 1) > 0 || getNumCardCount(colorEigen, 9) > 0) {
            return true;
        }
    }
    return false;
}

bool MahjongLogic::isLianQiDui(const Matrix &m) const {
    if (!isQiDui(m)) return false;
    
    QVector<int> validColors = {0, 1, 2};
    for (int color : validColors) {
        Eigen colorEigen = m.colors[color];
        if (getEigenCardCount(colorEigen) != 14) continue;
        
        // 检查是否是连续的7对
        bool isLian = true;
        for (int start = 1; start <= 3; ++start) {
            isLian = true;
            for (int i = 0; i < 7; ++i) {
                if (getNumCardCount(colorEigen, start + i) != 2) {
                    isLian = false;
                    break;
                }
            }
            if (isLian) return true;
        }
    }
    
    return false;
}

int MahjongLogic::getGenCount(const Matrix &m) const {
    int genCount = 0;
    QVector<int> validColors = {0, 1, 2};
    
    for (int color : validColors) {
        Eigen colorEigen = m.colors[color];
        // 计算有4张的牌
        Eigen res = colorEigen & 0x444444444LL;
        while (res != 0) {
            res &= (res - 1);
            genCount++;
        }
    }
    
    return genCount;
}

// ========== 番型字符串 ==========

QString MahjongLogic::fanToString(MainFan fan) {
    static QHash<MainFan, QString> nameMap;
    if (nameMap.isEmpty()) {
        nameMap[MainFan::PingHu] = QString::fromUtf8("\xe5\xb9\xb3\xe8\x83\xa1");
        nameMap[MainFan::PengPengHu] = QString::fromUtf8("\xe7\xa2\xb0\xe7\xa2\xb0\xe8\x83\xa1");
        nameMap[MainFan::QingYiSe] = QString::fromUtf8("\xe6\xb8\x85\xe4\xb8\x80\xe8\x89\xb2");
        nameMap[MainFan::QiDui] = QString::fromUtf8("\xe4\xb8\x83\xe5\xaf\xb9");
        nameMap[MainFan::QingDui] = QString::fromUtf8("\xe6\xb8\x85\xe5\xaf\xb9");
        nameMap[MainFan::LongQiDui] = QString::fromUtf8("\xe9\xbe\x99\xe4\xb8\x83\xe5\xaf\xb9");
        nameMap[MainFan::QingQiDui] = QString::fromUtf8("\xe6\xb8\x85\xe4\xb8\x83\xe5\xaf\xb9");
        nameMap[MainFan::QingYaoJiu] = QString::fromUtf8("\xe6\xb8\x85\xe5\xb9\xba\xe4\xb9\x9d");
        nameMap[MainFan::TianHu] = QString::fromUtf8("\xe5\xa4\xa9\xe8\x83\xa1");
        nameMap[MainFan::DiHu] = QString::fromUtf8("\xe5\x9c\xb0\xe8\x83\xa1");
        nameMap[MainFan::QingLongQiDui] = QString::fromUtf8("\xe9\x9d\x92\xe9\xbe\x99\xe4\xb8\x83\xe5\xaf\xb9");
        nameMap[MainFan::LianQiDui] = QString::fromUtf8("\xe8\xbf\x9e\xe4\xb8\x83\xe5\xaf\xb9");
        nameMap[MainFan::ShiBaLuoHan] = QString::fromUtf8("\xe5\x8d\x81\xe5\x85\xab\xe7\xbd\x97\xe6\xb1\x89");
        nameMap[MainFan::JiuLianBaoDeng] = QString::fromUtf8("\xe4\xb9\x9d\xe8\x8e\xb2\xe5\xae\x9d\xe7\x81\xaf");
    }
    return nameMap.value(fan, QString::fromUtf8("\xe6\x9c\xaa\xe7\x9f\xa5"));
}

QString MahjongLogic::fanToString(ExtraFan fan) {
    static QHash<ExtraFan, QString> nameMap;
    if (nameMap.isEmpty()) {
        nameMap[ExtraFan::MenQing] = QString::fromUtf8("\xe9\x97\xa8\xe6\xb8\x85");
        nameMap[ExtraFan::ZiMo] = QString::fromUtf8("\xe8\x87\xaa\xe6\x91\xb8");
        nameMap[ExtraFan::Gen] = QString::fromUtf8("\xe6\xa0\xb9");
        nameMap[ExtraFan::GangShangPao] = QString::fromUtf8("\xe6\x9d\xa0\xe4\xb8\x8a\xe7\x82\xae");
        nameMap[ExtraFan::DaiYaoJiu] = QString::fromUtf8("\xe5\xb8\xa6\xe5\xb9\xba\xe4\xb9\x9d");
        nameMap[ExtraFan::QuanQiuRen] = QString::fromUtf8("\xe5\x85\xa8\xe6\xb1\x82\xe4\xba\xba");
        nameMap[ExtraFan::QiangGangHu] = QString::fromUtf8("\xe6\x8a\xa2\xe6\x9d\xa0\xe8\x83\xa1");
        nameMap[ExtraFan::GangShangKaiHua] = QString::fromUtf8("\xe6\x9d\xa0\xe4\xb8\x8a\xe5\xbc\x80\xe8\x8a\xb1");
        nameMap[ExtraFan::HaiDiLaoYue] = QString::fromUtf8("\xe6\xb5\xb7\xe5\xba\x95\xe6\x8d\x9e\xe6\x9c\x88");
        nameMap[ExtraFan::MiaoShouHuiChun] = QString::fromUtf8("\xe5\xa6\x99\xe6\x89\x8b\xe5\x9b\x9e\xe6\x98\xa5");
    }
    return nameMap.value(fan, QString::fromUtf8("\xe6\x9c\xaa\xe7\x9f\xa5"));
}

int MahjongLogic::mainFanScore(MainFan fan) {
    static QHash<MainFan, int> scoreMap = {
        {MainFan::PingHu, 1},
        {MainFan::PengPengHu, 2},
        {MainFan::QingYiSe, 4},
        {MainFan::QiDui, 4},
        {MainFan::QingDui, 8},
        {MainFan::LongQiDui, 8},
        {MainFan::QingQiDui, 16},
        {MainFan::QingYaoJiu, 16},
        {MainFan::TianHu, 32},
        {MainFan::DiHu, 32},
        {MainFan::QingLongQiDui, 32},
        {MainFan::LianQiDui, 64},
        {MainFan::ShiBaLuoHan, 64},
        {MainFan::JiuLianBaoDeng, 64}
    };
    return scoreMap.value(fan, 0);
}

int MahjongLogic::extraFanScore(ExtraFan fan) {
    static QHash<ExtraFan, int> scoreMap = {
        {ExtraFan::MenQing, 1},
        {ExtraFan::ZiMo, 1},
        {ExtraFan::Gen, 2},
        {ExtraFan::GangShangPao, 2},
        {ExtraFan::DaiYaoJiu, 2},
        {ExtraFan::QuanQiuRen, 4},
        {ExtraFan::QiangGangHu, 4},
        {ExtraFan::GangShangKaiHua, 4},
        {ExtraFan::HaiDiLaoYue, 8},
        {ExtraFan::MiaoShouHuiChun, 8}
    };
    return scoreMap.value(fan, 0);
}

// ========== 生成胡牌表 ==========

void MahjongLogic::generateHuMap() {
    m_huMap = genLaiziMap(9, 4);  // 生成支持4个癞子的表
}

template<typename Func>
void MahjongLogic::combine(const QVector<Eigen> &data, int start, QVector<Eigen> &selected, int count, Func callback) {
    if (selected.size() == count) {
        callback(selected);
        return;
    }
    
    for (int i = start; i < data.size(); ++i) {
        selected.push_back(data[i]);
        combine(data, i, selected, count, callback);
        selected.pop_back();
    }
}

QHash<Eigen, int> MahjongLogic::genHuMapForType(int maxNum) {
    int maxHandcardCount = 17;
    QHash<Eigen, int> huMap;
    
    for (int mianziCnt = 1; mianziCnt <= (maxHandcardCount - 2) / 3; ++mianziCnt) {
        QVector<Eigen> data;
        data.push_back(0);  // 没有面子的情况
        
        // 添加刻子
        for (int num = 1; num <= maxNum; ++num) {
            data.push_back(KEZI_ARR[num]);
        }
        
        // 添加顺子（只针对数字牌）
        if (maxNum == 9) {
            for (int _ = 0; _ <= mianziCnt; ++_) {
                for (int num = 1; num <= 7; ++num) {
                    data.push_back(SHUNZI_ARR[num]);
                }
            }
        }
        
        QVector<Eigen> selected;
        combine(data, 0, selected, mianziCnt, [&](const QVector<Eigen> &selectData) {
            Eigen sum = 0;
            for (Eigen e : selectData) sum += e;
            
            if (!huMap.contains(sum)) {
                for (int eyeNum = 0; eyeNum <= maxNum; ++eyeNum) {
                    Eigen testEigen = sum + EYES_ARR[eyeNum];
                    if (isValidCardType(testEigen, maxNum)) {
                        huMap[testEigen] = 0;
                    }
                }
            }
        });
    }
    
    return huMap;
}

QHash<Eigen, int> MahjongLogic::genLaiziMap(int maxNum, int targetQueCount) {
    QHash<Eigen, int> huMap = genHuMapForType(maxNum);
    QHash<Eigen, int> resultMap = huMap;
    
    for (int queCount = 1; queCount <= targetQueCount; ++queCount) {
        QHash<Eigen, int> newMap;
        
        for (auto it = huMap.begin(); it != huMap.end(); ++it) {
            Eigen eigen = it.key();
            int oldQueCount = it.value();
            
            if (oldQueCount + 1 > queCount) continue;
            
            for (int num = 1; num <= maxNum; ++num) {
                if (getNumCardCount(eigen, num) >= 1) {
                    Eigen newEigen = eigen - EIGEN_MAP[num];
                    if (newEigen == 0) continue;
                    
                    if (!resultMap.contains(newEigen) || resultMap[newEigen] > oldQueCount + 1) {
                        resultMap[newEigen] = oldQueCount + 1;
                        newMap[newEigen] = oldQueCount + 1;
                    }
                }
            }
        }
        
        huMap = newMap;
    }
    
    return resultMap;
}

bool MahjongLogic::isValidCardType(Eigen eigen, int maxNum) const {
    for (int num = 1; num <= maxNum; ++num) {
        if (getNumCardCount(eigen, num) > 4) {
            return false;
        }
    }
    return true;
}
