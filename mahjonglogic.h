#ifndef MAHJONGLOGIC_H
#define MAHJONGLOGIC_H

#include <QHash>
#include <QVector>
#include <QPair>
#include "mahjongtile.h"

// 麻将算法库 - 基于特征值查表法
// 参考：C# MahjongLogic 实现

// 特征值类型
using Eigen = qint64;

// 番型枚举
enum class MainFan {
    PingHu = 0,        // 平胡 1番
    PengPengHu,        // 碰碰胡 2番
    QingYiSe,          // 清一色 4番
    QiDui,             // 七对 4番
    QingDui,           // 清对 8番
    LongQiDui,         // 龙七对 8番
    QingQiDui,         // 清七对 16番
    QingYaoJiu,        // 清幺九 16番
    TianHu,            // 天胡 32番
    DiHu,              // 地胡 32番
    QingLongQiDui,     // 青龙七对 32番
    LianQiDui,         // 连七对 64番
    ShiBaLuoHan,       // 十八罗汉 64番
    JiuLianBaoDeng     // 九莲宝灯 64番
};

enum class ExtraFan {
    MenQing = 0,       // 门清 1番
    ZiMo,              // 自摸 1番
    Gen,               // 根 2番
    GangShangPao,      // 杠上炮 2番
    DaiYaoJiu,         // 带幺九 2番
    QuanQiuRen,        // 全求人 4番
    QiangGangHu,       // 抢杠胡 4番
    GangShangKaiHua,   // 杠上开花 4番
    HaiDiLaoYue,       // 海底捞月 8番
    MiaoShouHuiChun    // 妙手回春 8番
};

// 为枚举类型提供 qHash 函数（QHash 需要）
inline uint qHash(MainFan key, uint seed = 0) noexcept {
    return ::qHash(static_cast<int>(key), seed);
}

inline uint qHash(ExtraFan key, uint seed = 0) noexcept {
    return ::qHash(static_cast<int>(key), seed);
}

// 麻将逻辑计算类
class MahjongLogic {
public:
    MahjongLogic();
    ~MahjongLogic();

    // 初始化（生成查表）
    void initialize();

    // 设置癞子牌
    void setLaiziTile(const MahjongTile &tile);
    MahjongTile getLaiziTile() const { return m_laiziTile; }
    bool isLaizi(const MahjongTile &tile) const;

    // 核心判断函数
    bool isHu(const QVector<MahjongTile> &handCards) const;        // 是否胡牌
    bool isTing(const QVector<MahjongTile> &handCards) const;      // 是否听牌
    QVector<MahjongTile> getTingCards(const QVector<MahjongTile> &handCards) const; // 获取听的牌

    // 番数计算
    struct FanResult {
        MainFan mainFan;
        QVector<ExtraFan> extraFans;
        int totalScore;
    };
    FanResult calculateFans(const QVector<MahjongTile> &handCards) const;

    // 工具函数
    static int cardToInt(const MahjongTile &tile);
    static MahjongTile intToCard(int card);
    static QString fanToString(MainFan fan);
    static QString fanToString(ExtraFan fan);
    static int mainFanScore(MainFan fan);
    static int extraFanScore(ExtraFan fan);

private:
    // 特征值映射表
    static const Eigen EIGEN_MAP[10];
    static const Eigen SHIFT_MAP[10];
    static const Eigen KEZI_ARR[10];      // 刻子特征值
    static const Eigen SHUNZI_ARR[8];     // 顺子特征值
    static const Eigen EYES_ARR[10];      // 将牌特征值

    // 查表
    QHash<Eigen, int> m_huMap;  // 胡牌表：value表示需要的癞子数
    MahjongTile m_laiziTile;    // 当前癞子牌
    bool m_hasLaizi;            // 是否设置了癞子

    // 内部辅助函数
    struct Matrix {
        Eigen colors[5];  // 万、筒、条、风、箭
        int laiziCount;
        int cardCount;
    };

    Matrix cardsToMatrix(const QVector<MahjongTile> &cards) const;
    void matrixAddCard(Matrix &m, int card) const;
    void matrixRemoveCard(Matrix &m, int card) const;

    static int getCardNum(int card);
    static int getCardColor(int card);
    static int makeCard(int color, int num);
    static int getEigenCardCount(Eigen eigen);
    static int getNumCardCount(Eigen eigen, int num);
    static bool isEigenInclude(Eigen eigen, Eigen deigen);

    // 判断函数
    bool isHuMatrix(const Matrix &m) const;
    bool isTingMatrix(const Matrix &m) const;
    bool matchShape(const Matrix &m, int maxLack) const;
    int isEigenMatch(Eigen eigen) const;

    // 七对判断
    bool isQiDui(const Matrix &m) const;
    bool isTingQiDui(const Matrix &m) const;
    bool matchQiDuiShape(const Matrix &m, int maxLack) const;
    QVector<int> getTingQiDuiCard(const Matrix &m) const;

    // 番型判断
    bool isQingYiSe(const Matrix &m, int &outColor) const;
    bool isPengPengHu(const Matrix &m) const;
    bool isDaiYaoJiu(const Matrix &m) const;
    bool isLianQiDui(const Matrix &m) const;
    bool withoutShunzi(const Matrix &m) const;
    int getGenCount(const Matrix &m) const;

    // 生成胡牌表
    void generateHuMap();
    QHash<Eigen, int> genHuMapForType(int maxNum);
    QHash<Eigen, int> genLaiziMap(int maxNum, int targetQueCount);
    bool isValidCardType(Eigen eigen, int maxNum) const;

    // 组合算法辅助
    template<typename Func>
    void combine(const QVector<Eigen> &data, int start, QVector<Eigen> &selected, int count, Func callback);
};

#endif // MAHJONGLOGIC_H
