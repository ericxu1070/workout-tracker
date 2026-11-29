package dev.gzclp.tracker.engine

/**
 * How each catalog exercise is done, in two or three plain sentences: the setup, the movement, one cue. Each matches what
 * the exercise's figure does. Edit the text here; a weighted_ or assisted_ variant reads its base move's text plus one line.
 */
object Descriptions {
    private val base = mapOf(
        "squat" to "Set the bar across your upper back, feet a little wider than your hips and toes turned out. Sit down between your heels until your hips pass your knees, then stand back up. Keep your chest up and your knees tracking over your toes.",
        "bench" to "Lie on the bench with your eyes under the bar, feet flat and shoulder blades pulled together. Lower the bar to your lower chest, then press it back up over your shoulders. Keep your upper back tight against the bench the whole set.",
        "deadlift" to "Stand with the bar over the middle of your feet, hinge down and grip it just outside your legs. Push the floor away and stand up tall, then lower it the same way. Keep the bar close to your legs all the way.",
        "romanian_deadlift" to "Stand tall holding the bar at your thighs, knees soft. Push your hips back and slide the bar down your legs until you feel your hamstrings stretch, then drive your hips forward to stand. Your knees stay nearly still while your hips do the work.",
        "ohp" to "Stand with the bar resting on your front shoulders, hands just outside them. Press it straight up over the middle of your head, moving your head back out of its way, then lower it to your shoulders. Squeeze your glutes so your lower back stays flat.",
        "barbell_row" to "Hinge forward with your back flat and let the bar hang at arm's length, overhand grip. Pull it to your lower chest, then lower it under control. Keep your torso still: the arms and back move, not the hips.",
        "lat_pulldown" to "Sit with your thighs under the pads and take the bar wider than your shoulders. Pull it down to your upper chest, leaning back only slightly, then let it rise until your arms are straight. Think of driving your elbows down toward your hips.",
        "dumbbell_row" to "Kneel one knee and the same hand on a bench, the other foot on the floor and the dumbbell hanging from your free hand. Pull it up beside your ribs, then lower it until your arm is straight. Keep your back flat and your shoulders square to the floor.",
        "seated_cable_row" to "Sit with your feet braced and take the handle with straight arms, leaning a little forward. Sit tall as you pull the handle in to your stomach, then let your arms straighten again. Squeeze your shoulder blades together at the end of each pull.",
        "incline_db_press" to "Lie back on an incline bench with a dumbbell in each hand above your chest. Lower them out to the sides of your upper chest, forearms upright, then press them back up. Keep your feet planted and your back against the pad.",
        "chest_fly" to "Stand between two high cable pulleys in a split stance, a handle in each hand and arms out wide. Sweep your hands down and together in front of your chest with a slight bend in the elbows, then let them open back out. The elbows keep the same bend the whole way.",
        "lateral_raise" to "Stand tall with a dumbbell at each side. Raise them out to the sides until your arms are level with your shoulders, elbows slightly bent, then lower slowly. Lead with your elbows, not your hands.",
        "rear_delt_fly" to "Hinge forward with a flat back and let a dumbbell hang from each hand. Sweep your arms out to the sides until they are level with your back, then lower them. Keep a soft bend in your elbows and your neck long.",
        "face_pull" to "Set a rope on a cable at face height and hold an end in each hand, arms straight. Pull the rope toward your face, spreading the ends apart and your elbows high and wide, then let it go back. Finish with your hands beside your ears.",
        "barbell_curl" to "Stand tall holding the bar at your thighs with an underhand grip. Bend your elbows to curl it up to your shoulders, then lower it until your arms are straight. Keep your elbows at your sides and your body still.",
        "hammer_curl" to "Stand tall with a dumbbell at each side, palms facing in. Curl them up toward your shoulders without turning your wrists, then lower them all the way. Keep your elbows pinned to your sides.",
        "tricep_pushdown" to "Stand facing a high cable with a straight bar, elbows bent and tucked at your sides. Push the bar down until your arms are straight, then let it rise back to about chest height. Only your forearms move.",
        "overhead_tricep_extension" to "Stand tall holding one dumbbell overhead with both hands. Bend your elbows to lower it behind your head, then straighten your arms to lift it back up. Keep your elbows pointing up and close to your head.",
        "leg_press" to "Sit in the machine with your back against the pad and your feet hip width on the platform. Lower the sled until your knees come toward your chest, then press it back up without locking your knees. Keep your lower back flat on the pad.",
        "leg_curl" to "Lie face down on the machine with the pad just above your heels. Curl your heels up toward your glutes, then lower them until your legs are straight. Keep your hips pressed into the bench.",
        "leg_extension" to "Sit in the machine with your back against the pad and the roller in front of your ankles. Straighten your legs to lift the roller, then lower it until your knees are bent again. Pause briefly with your legs straight.",
        "calf_raise" to "Stand with the balls of your feet on the edge of a step, a dumbbell in each hand. Let your heels drop below the step, then rise as high as you can onto your toes. Pause at the top before lowering.",
        "push_up" to "Set your hands under your shoulders with your body straight from heels to head. Lower your chest to the floor, then push back up. Keep your hips in line, neither sagging nor piking.",
        "pull_up" to "Hang from the bar with an overhand grip, hands wider than your shoulders. Pull until your chin clears the bar, then lower to a full hang. Lead with your chest and keep your legs still.",
        "chin_up" to "Hang from the bar with an underhand grip, hands about shoulder width apart. Pull until your chin clears the bar, then lower to a full hang. Drive your elbows down toward your ribs.",
        "dip" to "Support yourself on parallel bars with straight arms. Lean your chest slightly forward and bend your elbows until your upper arms are level, then press back up. Keep your shoulders down, away from your ears.",
        "muscle_up" to "Hang from the bar with an overhand grip. Pull hard until your chest reaches the bar, roll your chest over it and press up to straight arms on top. Lower back down the same way.",
        "inverted_row" to "Lie under a bar set at about waist height, grip it and straighten your body from heels to head. Pull your chest up to the bar, then lower until your arms are straight. Keep your body rigid like a plank.",
        "pistol_squat" to "Stand on one leg with the other held straight out in front. Sit down on the standing leg as low as you can control, then stand back up. Keep your heel down and reach your arms forward for balance.",
        "handstand_press" to "Kick up into a handstand with your hands shoulder width apart, your body straight from hands to heels. Bend your elbows to lower your head toward the floor between your hands, then press back to straight arms. Keep your body tight so it stays in one line.",
    )

    /** How [id] is done: its base move's text, plus what its weighted or assisted gear changes; null for an exercise with none. */
    fun of(id: String): String? {
        val core = id.removePrefix("weighted_").removePrefix("assisted_")
        val text = base[core] ?: return null
        return when {
            id.startsWith("weighted_") -> "$text " + when (core) {
                "push_up" -> "A plate rests on your back for added load."
                "inverted_row" -> "A plate rests on your stomach for added load."
                "pistol_squat" -> "Hold a dumbbell at your chest for added load."
                else -> "A belt around your hips carries a plate for added load."
            }
            id.startsWith("assisted_") -> "$text " + when (core) {
                "push_up" -> "Putting your hands on a box makes it lighter."
                "inverted_row" -> "Bending your knees with your feet flat makes it lighter."
                "pistol_squat" -> "Hold a post in front of you for support."
                else -> "A band under your knees takes some of your weight."
            }
            else -> text
        }
    }
}
