namespace Repsilon.Daily

def notices : List (String × Nat) := [("REST", 1), ("WEIGH_IN", 2), ("MEAL", 3), ("STRETCH", 4), ("WATER", 5), ("WORKOUT", 6), ("QUICK_LOG", 7), ("CARDIO", 8)]

def habitCodes : List (String × Nat) := [("WEIGH_IN", 1), ("MEAL", 2), ("STRETCH", 3), ("WATER", 4), ("WORKOUT", 5)]

theorem notice_ids_unique : (notices.map (·.2)).Nodup := by decide

theorem notice_names_unique : (notices.map (·.1)).Nodup := by decide

theorem habit_codes_unique : (habitCodes.map (·.2)).Nodup := by decide

theorem every_reminder_has_a_notice : habitCodes.all (fun h => notices.any (·.1 == h.1)) = true := by decide

theorem cardio_no_longer_meets_a_meal :
    notices.lookup "CARDIO" ≠ notices.lookup "MEAL" := by decide

end Repsilon.Daily
