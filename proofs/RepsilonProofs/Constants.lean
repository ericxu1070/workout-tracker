import Mathlib

namespace Repsilon

def e1rmMaxReps : ℕ := 12
def epleyDivisor : ℚ := 30
def rpeMax : ℚ := 10
def defaultRir : ℚ := 2
def targetRirMain : ℚ := 2
def targetRirAccessory : ℚ := 3
def emaUp : ℚ := 0.4
def emaDown : ℚ := 0.15
def emaManual : ℚ := 0.6
def standingDays : ℕ := 90
def rankMin : ℤ := 1
def rankMax : ℤ := 99

def fullSetsPerWeek : ℚ := 10
def primaryCredit : ℚ := 1
def secondaryCredit : ℚ := 0.5
def groupTargetSets : ℚ := 10
def failureFactor : ℚ := 3
def fullFatigue : ℚ := 8
def recoveredAt : ℚ := 0.9
def bigHours : ℚ := 24
def smallHours : ℚ := 18
def untrainedFull : ℕ := 14
def untrainedAfter : ℕ := 2
def homeSets : ℕ := 3
def homeHoldSec : ℕ := 30

def kgPerLb : ℚ := 0.45359237
def mlPerKg : ℚ := 30
def defaultGoalMl : ℚ := 2500
def liftMlPerHour : ℚ := 500
def cardioMlPerHour : ℚ := 1000
def maxActivityMl : ℚ := 2000
def goalMinMl : ℤ := 500
def goalMaxMl : ℤ := 8000
def activeHours : ℕ := 14
def deficitThresholdMl : ℤ := 500
def minReminderIntervalMinutes : ℕ := 90

def restT1 : ℕ := 180
def restT2 : ℕ := 120
def restT3 : ℕ := 60
def restCycle : ℕ := 90
def restCustom : ℕ := 120
def waveRestHeavy : ℕ := 180
def waveRestMid : ℕ := 120
def waveRestLight : ℕ := 90
def waveHeavyUpTo : ℕ := 5
def waveMidUpTo : ℕ := 10

def t1Stages : List (ℕ × ℕ) := [(5, 3), (6, 2), (10, 1)]
def t2Stages : List (ℕ × ℕ) := [(3, 10), (3, 8), (3, 6)]
def t3Stages : List (ℕ × ℕ) := [(3, 15)]
def t3BumpReps : ℕ := 25
def t3Increment : ℕ := 5
def upperIncrement : ℕ := 5
def lowerIncrement : ℕ := 10
def upperT2ResetBump : ℕ := 15
def lowerT2ResetBump : ℕ := 20
def t1FromFiveRm : ℚ := 0.85
def t2FromFiveRm : ℚ := 0.65

def cycleWave : List (ℕ × ℕ) := [(3, 12), (3, 10), (3, 8)]
def cycleFromFiveRm : ℚ := 0.65
def cycleBump : ℕ := 5
def holdWave : List ℕ := [30, 40, 50]
def planWeeksMax : ℕ := 4
def planHoldStep : ℕ := 5
def warmupScheme : List (ℚ × ℕ) := [(0.4, 5), (0.6, 5), (0.8, 3)]

def pistolFactor : ℚ := 0.94
def squatFactor : ℚ := 0.88
def dipFactor : ℚ := 0.96
def ringDipFactor : ℚ := 0.96
def benchDipFactor : ℚ := 0.6
def pushUpFactor : ℚ := 0.64
def kneePushUpFactor : ℚ := 0.49
def inclinePushUpFactor : ℚ := 0.48
def declinePushUpFactor : ℚ := 0.72
def diamondPushUpFactor : ℚ := 0.65
def archerPushUpFactor : ℚ := 0.65
def oneArmPushUpFactor : ℚ := 0.65
def pullUpFactor : ℚ := 1
def invertedRowFactor : ℚ := 0.7
def bulgarianSplitSquatFactor : ℚ := 0.6

def oneSidedHoldSec : ℕ := 60
def kcalDefault : ℕ × ℕ := (400, 650)
def kjPerKcal : ℚ := 4.184
def averageDays : ℕ := 7
def liftFullMin : ℚ := 75
def cardioFullMin : ℚ := 60
def cardioFullRpe : ℚ := 7
def stretchFullMin : ℚ := 30
def defaultCardioRpe : ℚ := 6
def cardioGoalMin : ℕ := 150
def minutesPerSet : ℕ := 3

def gzclpDays : ℕ := 4
def broDays : ℕ := 5
def pplDays : ℕ := 6
def upperLowerDays : ℕ := 4
def fullBodyDays : ℕ := 3

end Repsilon
