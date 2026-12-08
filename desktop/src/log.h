#pragma once

#include <QByteArray>
#include <QDateTime>
#include <QHash>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QVariantMap>
#include <QVector>

struct LoggedSet {
    QString session, exercise, tier;
    int index = 0, reps = 0, weight = 0;
    bool amrap = false;
    int rest = -1, restTarget = -1;
    double rpe = 0;
    double addedLb = 0;
    bool hasAddedLb = false;
    double bodyweightLb = 0;
    bool hasBodyweightLb = false;
    QDateTime ts;
    qint64 order = 0;
};

struct Session {
    QString id, program;
    QDateTime start;
    int durationSec = 0;
    int sets = 0;
    bool quick = false;
};

struct ProgressionEvent {
    QString session, exercise, tier, kind, fromStage, toStage;
    int fromWeight = 0, toWeight = 0;
    QDateTime ts;
};

struct DayWeight {
    QDate day;
    double weight = 0;
};

struct Cardio {
    QString id, activity, name;
    QDateTime start;
    int durationSec = 0, distanceM = 0;
};

struct ExerciseMeta {
    QString exercise;
    double bodyweightFactor = -1.0;
    QString parent;
    double parentRatio = 0.0;
};

struct WaterEntry {
    QString id;
    QDateTime at;
    int ml = 0;
};

struct StretchEntry {
    QString id, routine;
    QDateTime at;
    int durationSec = 0;
    QStringList moves;
};

struct Log {
    QHash<QString, QString> names;
    QHash<QString, ExerciseMeta> meta;
    QVector<LoggedSet> sets;
    QVector<Session> sessions;
    QVector<ProgressionEvent> events;
    QVector<DayWeight> bodyWeight;
    QVector<Cardio> cardio;
    QVector<WaterEntry> water;
    QVector<StretchEntry> stretches;
    QHash<QString, QString> routineNames;


    QString name(const QString &exercise) const;
};

Log parseLog(const QByteArray &bytes);

extern const QSet<QString> kReadTypes;
extern const QSet<QString> kSkippedTypes;

QVariantMap dashboard(const Log &log);
