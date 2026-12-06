#include "log.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSet>
#include <algorithm>

namespace {

const QSet<QString> kHolds{"plank", "side_plank", "wall_sit", "dead_hang", "flexed_arm_hang", "l_sit",
                          "hollow_hold", "superman_hold", "wall_handstand_hold", "glute_bridge_hold"};

QDateTime parseTime(const QJsonValue &value) {
    return QDateTime::fromString(value.toString(), Qt::ISODate);
}

// Applies an exercise_remap to one earlier line (docs/log-format.md); false drops the line.
bool remap(QJsonObject &o, const QJsonObject &r) {
    const QString from = r["from"].toString(), to = r["to"].toString(), type = o["type"].toString();
    if ((type == "exercise_define" || type == "exercise_meta") && o["exercise"].toString() == from)
        return false;
    if (o["parent"].toString() == from)
        o["parent"] = to;
    if (o["exercise"].toString() != from)
        return true;
    o["exercise"] = to;
    // The weight typed for a bodyweight move was the body weight: nothing was added.
    if (type == "set" && r["bodyweight"].toBool() && !o.contains("added_lb") && !o.contains("bodyweight_lb")) {
        if (o["weight"].toInt() > 0)
            o["bodyweight_lb"] = o["weight"].toInt();
        o["added_lb"] = 0;
        o["weight"] = 0;
    }
    return true;
}

// One exercise at one tier in one session.
QString slotKey(const QString &session, const QString &exercise, const QString &tier) {
    return session + '\x1f' + exercise + '\x1f' + tier;
}

QString setKey(const QJsonObject &o) {
    return o["session_id"].toString() + '\x1f' + o["exercise"].toString() + '\x1f' + o["tier"].toString() + '\x1f'
           + QString::number(o["set_index"].toInt());
}

}

QString Log::name(const QString &exercise) const {
    if (names.contains(exercise))
        return names.value(exercise);
    QString pretty = exercise;
    pretty.replace('_', ' ');
    if (!pretty.isEmpty())
        pretty[0] = pretty[0].toUpper();
    return pretty;
}

const QSet<QString> kReadTypes{"exercise_define", "session_start", "session_end", "session_edit", "set", "set_clear",
                               "progression", "body_weight", "body_weight_clear", "cardio", "cardio_clear", "exercise_meta",
                               "water", "water_clear", "stretch", "stretch_clear", "stretch_routine_define", "exercise_remap"};

// Program setup and rotation, swaps (sets name the exercise done), a stretch routine's removal (its sessions keep their
// name), an open cardio session, and meal estimates (no desktop view) change nothing the dashboard shows.
const QSet<QString> kSkippedTypes{"program_start", "program", "increments", "program_define", "program_remove", "day_exercises",
                                  "exercise_swap", "stretch_routine_remove", "cardio_start", "food_estimate"};

Log parseLog(const QByteArray &bytes) {

    QList<QByteArray> lines = bytes.split('\n');
    // The last piece is either empty (the file ends with \n) or an append in progress.
    lines.removeLast();

    QVector<QJsonObject> objects;
    for (const QByteArray &line : lines) {
        if (line.trimmed().isEmpty())
            continue;
        const QJsonObject o = QJsonDocument::fromJson(line).object();
        if (o["v"].toInt() != 2 || !kReadTypes.contains(o["type"].toString()))
            continue;
        objects.append(o);
    }
    std::stable_sort(objects.begin(), objects.end(),
                     [](const QJsonObject &a, const QJsonObject &b) { return a["seq"].toInteger() < b["seq"].toInteger(); });

    // Each remap rewrites the lines before it, in log order.
    for (qsizetype i = 0; i < objects.size(); ++i) {
        if (objects[i]["type"].toString() != "exercise_remap")
            continue;
        const QJsonObject r = objects[i];
        QVector<QJsonObject> kept;
        for (qsizetype j = 0; j < objects.size(); ++j)
            if (j >= i || remap(objects[j], r))
                kept.append(objects[j]);
        i -= objects.size() - kept.size();
        objects = kept;
    }

    Log log;
    QHash<QString, LoggedSet> sets;
    QSet<QString> loggedSlots;
    QHash<QString, QJsonObject> weighIns;
    QHash<QString, Session> ended;
    QSet<QString> quick;
    QHash<QString, Cardio> cardio;
    QHash<QString, WaterEntry> waterEntries;
    QHash<QString, StretchEntry> stretchEntries;

    for (const QJsonObject &o : objects) {
        const QString type = o["type"].toString();
        if (type == "exercise_define") {
            log.names.insert(o["exercise"].toString(), o["name"].toString());
        } else if (type == "exercise_meta") {
            ExerciseMeta m;
            m.exercise = o["exercise"].toString();
            if (o.contains("bodyweight_factor"))
                m.bodyweightFactor = o["bodyweight_factor"].toDouble();
            m.parent = o["parent"].toString();
            m.parentRatio = o["parent_ratio"].toDouble();
            log.meta.insert(m.exercise, m);
        } else if (type == "set") {
            const QString key = setKey(o);
            loggedSlots.insert(slotKey(o["session_id"].toString(), o["exercise"].toString(), o["tier"].toString()));
            LoggedSet s;
            s.session = o["session_id"].toString();
            s.exercise = o["exercise"].toString();
            s.tier = o["tier"].toString();
            s.index = o["set_index"].toInt();
            s.reps = kHolds.contains(s.exercise) ? 0 : o["actual_reps"].toInt();
            s.weight = o["weight"].toInt();
            s.amrap = o["amrap"].toBool();
            s.rest = o["rest_sec"].toInt(-1);
            s.restTarget = o["rest_target_sec"].toInt(-1);
            s.rpe = o["rpe"].toDouble();
            if (o.contains("added_lb")) {
                s.addedLb = o["added_lb"].toDouble();
                s.hasAddedLb = true;
            }
            if (o.contains("bodyweight_lb")) {
                s.bodyweightLb = o["bodyweight_lb"].toDouble();
                s.hasBodyweightLb = true;
            }
            // A correction replaces the values but the set keeps its place in the session.
            const auto previous = sets.constFind(key);
            s.ts = previous != sets.cend() ? previous->ts : parseTime(o["ts"]);
            s.order = previous != sets.cend() ? previous->order : o["seq"].toInteger();
            sets.insert(key, s);
        } else if (type == "set_clear") {
            sets.remove(setKey(o));
        } else if (type == "session_start") {
            if (o["mode"].toString() == "quick")
                quick.insert(o["session_id"].toString());
        } else if (type == "session_end") {
            Session s;
            s.id = o["session_id"].toString();
            s.quick = quick.contains(s.id);
            s.program = o["program"].toString();
            s.start = parseTime(o["started_at"]);
            s.durationSec = o["duration_sec"].toInt();
            ended.insert(s.id, s);
        } else if (type == "session_edit") {
            const auto it = ended.find(o["session_id"].toString());
            if (it != ended.end()) {
                it->durationSec = o["duration_sec"].toInt();
                // An edit can move the start too; one without started_at keeps it.
                if (o.contains("started_at"))
                    it->start = parseTime(o["started_at"]);
            }
        } else if (type == "progression") {
            ProgressionEvent e;
            e.session = o["session_id"].toString();
            e.exercise = o["exercise"].toString();
            e.tier = o["tier"].toString();
            e.kind = o["kind"].toString();
            e.fromStage = o["from_stage"].toString();
            e.toStage = o["to_stage"].toString();
            e.fromWeight = o["from_weight"].toInt();
            e.toWeight = o["to_weight"].toInt();
            e.ts = parseTime(o["ts"]);
            log.events.append(e);
        } else if (type == "body_weight") {
            weighIns.insert(o["entry_id"].toString(), o);
        } else if (type == "body_weight_clear") {
            weighIns.remove(o["entry_id"].toString());
        } else if (type == "cardio") {
            const QString id = o["entry_id"].toString();
            cardio.insert(id, {id, o["activity"].toString(), o["name"].toString(), parseTime(o["started_at"]),
                               o["duration_sec"].toInt(), o["distance_m"].toInt()});
        } else if (type == "cardio_clear") {
            cardio.remove(o["entry_id"].toString());
        } else if (type == "water") {
            const QString id = o["id"].toString();
            waterEntries.insert(id, {id, parseTime(o["at"]), o["ml"].toInt()});
        } else if (type == "water_clear") {
            waterEntries.remove(o["id"].toString());
        } else if (type == "stretch") {
            const QString id = o["id"].toString();
            QStringList moves;
            const QJsonArray arr = o["moves"].toArray();
            for (const QJsonValue &v : arr)
                moves.append(v.toString());
            stretchEntries.insert(id, {id, o["routine"].toString(), parseTime(o["at"]), o["duration_sec"].toInt(), moves});
        } else if (type == "stretch_clear") {
            stretchEntries.remove(o["id"].toString());
        } else if (type == "stretch_routine_define") {
            log.routineNames.insert(o["routine"].toString(), o["name"].toString());
        }
    }

    for (const LoggedSet &s : std::as_const(sets)) {
        if (!ended.contains(s.session))
            continue;
        log.sets.append(s);
        ended[s.session].sets++;
    }
    std::sort(log.sets.begin(), log.sets.end(), [](const LoggedSet &a, const LoggedSet &b) { return a.order < b.order; });

    // An exercise deleted from a workout (every set cleared) takes back the progression it earned there.
    QSet<QString> leftSlots;
    for (const LoggedSet &s : std::as_const(log.sets))
        leftSlots.insert(slotKey(s.session, s.exercise, s.tier));
    log.events.removeIf([&](const ProgressionEvent &e) {
        const QString k = slotKey(e.session, e.exercise, e.tier);
        return !e.session.isEmpty() && loggedSlots.contains(k) && !leftSlots.contains(k);
    });

    log.sessions = ended.values().toVector();
    std::sort(log.sessions.begin(), log.sessions.end(),
              [](const Session &a, const Session &b) { return a.start < b.start; });

    log.cardio = cardio.values().toVector();
    std::sort(log.cardio.begin(), log.cardio.end(), [](const Cardio &a, const Cardio &b) { return a.start < b.start; });

    log.water = waterEntries.values().toVector();
    std::sort(log.water.begin(), log.water.end(), [](const WaterEntry &a, const WaterEntry &b) { return a.at < b.at; });

    log.stretches = stretchEntries.values().toVector();
    std::sort(log.stretches.begin(), log.stretches.end(), [](const StretchEntry &a, const StretchEntry &b) { return a.at < b.at; });

    // A day's body weight is its earliest weigh-in, on the clock it was written with.
    QHash<QDate, QDateTime> earliest;
    QHash<QDate, double> dayWeight;
    for (const QJsonObject &o : std::as_const(weighIns)) {
        const QDateTime at = parseTime(o["at"]);
        const QDate day = at.date();
        if (!earliest.contains(day) || at < earliest[day]) {
            earliest[day] = at;
            dayWeight[day] = o["weight"].toDouble();
        }
    }
    for (auto it = dayWeight.cbegin(); it != dayWeight.cend(); ++it)
        log.bodyWeight.append({it.key(), it.value()});
    std::sort(log.bodyWeight.begin(), log.bodyWeight.end(),
              [](const DayWeight &a, const DayWeight &b) { return a.day < b.day; });
    return log;
}
