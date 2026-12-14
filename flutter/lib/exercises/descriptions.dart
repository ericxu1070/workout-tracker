/// How each catalog exercise is done, in two or three plain sentences: the
/// setup, the movement, one cue. A weighted_ or assisted_ variant reads its
/// base move's text plus one line.
abstract final class Descriptions {
  static const _base = {
    'squat': "Set the bar across your upper back, feet a little wider than your hips and toes turned out. Sit down between your heels until your hips pass your knees, then stand back up. Keep your chest up and your knees tracking over your toes.",
    'bench': "Lie on the bench with your eyes under the bar, feet flat and shoulder blades pulled together. Lower the bar to your lower chest, then press it back up over your shoulders. Keep your upper back tight against the bench the whole set.",
    'deadlift': "Stand with the bar over the middle of your feet, hinge down and grip it just outside your legs. Push the floor away and stand up tall, then lower it the same way. Keep the bar close to your legs all the way.",
    'romanian_deadlift': "Stand tall holding the bar at your thighs, knees soft. Push your hips back and slide the bar down your legs until you feel your hamstrings stretch, then drive your hips forward to stand. Your knees stay nearly still while your hips do the work.",
    'ohp': "Stand with the bar resting on your front shoulders, hands just outside them. Press it straight up over the middle of your head, moving your head back out of its way, then lower it to your shoulders. Squeeze your glutes so your lower back stays flat.",
    'barbell_row': "Hinge forward with your back flat and let the bar hang at arm's length, overhand grip. Pull it to your lower chest, then lower it under control. Keep your torso still: the arms and back move, not the hips.",
    'lat_pulldown': "Sit with your thighs under the pads and take the bar wider than your shoulders. Pull it down to your upper chest, leaning back only slightly, then let it rise until your arms are straight. Think of driving your elbows down toward your hips.",
    'dumbbell_row': "Kneel one knee and the same hand on a bench, the other foot on the floor and the dumbbell hanging from your free hand. Pull it up beside your ribs, then lower it until your arm is straight. Keep your back flat and your shoulders square to the floor.",
    'seated_cable_row': "Sit with your feet braced and take the handle with straight arms, leaning a little forward. Sit tall as you pull the handle in to your stomach, then let your arms straighten again. Squeeze your shoulder blades together at the end of each pull.",
    'incline_db_press': "Lie back on an incline bench with a dumbbell in each hand above your chest. Lower them out to the sides of your upper chest, forearms upright, then press them back up. Keep your feet planted and your back against the pad.",
    'chest_fly': "Stand between two high cable pulleys in a split stance, a handle in each hand and arms out wide. Sweep your hands down and together in front of your chest with a slight bend in the elbows, then let them open back out. The elbows keep the same bend the whole way.",
    'lateral_raise': "Stand tall with a dumbbell at each side. Raise them out to the sides until your arms are level with your shoulders, elbows slightly bent, then lower slowly. Lead with your elbows, not your hands.",
    'rear_delt_fly': "Hinge forward with a flat back and let a dumbbell hang from each hand. Sweep your arms out to the sides until they are level with your back, then lower them. Keep a soft bend in your elbows and your neck long.",
    'face_pull': "Set a rope on a cable at face height and hold an end in each hand, arms straight. Pull the rope toward your face, spreading the ends apart and your elbows high and wide, then let it go back. Finish with your hands beside your ears.",
    'barbell_curl': "Stand tall holding the bar at your thighs with an underhand grip. Bend your elbows to curl it up to your shoulders, then lower it until your arms are straight. Keep your elbows at your sides and your body still.",
    'hammer_curl': "Stand tall with a dumbbell at each side, palms facing in. Curl them up toward your shoulders without turning your wrists, then lower them all the way. Keep your elbows pinned to your sides.",
    'tricep_pushdown': "Stand facing a high cable with a straight bar, elbows bent and tucked at your sides. Push the bar down until your arms are straight, then let it rise back to about chest height. Only your forearms move.",
    'overhead_tricep_extension': "Stand tall holding one dumbbell overhead with both hands. Bend your elbows to lower it behind your head, then straighten your arms to lift it back up. Keep your elbows pointing up and close to your head.",
    'leg_press': "Sit in the machine with your back against the pad and your feet hip width on the platform. Lower the sled until your knees come toward your chest, then press it back up without locking your knees. Keep your lower back flat on the pad.",
    'leg_curl': "Lie face down on the machine with the pad just above your heels. Curl your heels up toward your glutes, then lower them until your legs are straight. Keep your hips pressed into the bench.",
    'leg_extension': "Sit in the machine with your back against the pad and the roller in front of your ankles. Straighten your legs to lift the roller, then lower it until your knees are bent again. Pause briefly with your legs straight.",
    'calf_raise': "Stand with the balls of your feet on the edge of a step, a dumbbell in each hand. Let your heels drop below the step, then rise as high as you can onto your toes. Pause at the top before lowering.",
    'dumbbell_bench_press': "Lie on a flat bench with a dumbbell in each hand above your chest, feet flat. Lower them out to the sides of your chest, forearms upright, then press them back up. Keep your shoulder blades pulled together on the bench.",
    'incline_bench_press': "Lie back on an incline bench with your eyes under the bar and your feet flat. Lower the bar to your upper chest, then press it back up over your shoulders. Keep your upper back tight against the pad.",
    'close_grip_bench_press': "Lie on the bench and take the bar with your hands about shoulder width apart. Lower it to your lower chest with your elbows close to your sides, then press it back up. Keep your wrists stacked over your elbows.",
    'machine_chest_press': "Sit with your back against the pad and take the handles beside your chest. Press them forward until your arms are straight, then let them come back slowly. Keep your shoulder blades against the pad.",
    'pec_deck': "Sit with your back against the pad and take the handles out to your sides at shoulder height, elbows soft. Squeeze your arms together in front of your chest, then let them open back out. The elbows keep the same bend the whole way.",
    'reverse_pec_deck': "Sit facing the machine with your chest on the pad and take the handles in front of you at shoulder height. Sweep your arms out and back until they are in line with your body, then bring them back slowly. Lead with your elbows, not your hands.",
    'cable_rear_delt_fly': "Stand between two cables set at shoulder height, each hand holding the cable from the opposite side, arms crossed in front of you. Pull your arms out wide until they are in line with your body, then let them cross again. Keep your elbows soft and your chest still.",
    'dumbbell_shoulder_press': "Sit tall against an upright bench with a dumbbell in each hand beside your shoulders, palms forward. Press them up until your arms are straight overhead, then lower them back to your shoulders. Keep your lower back against the pad.",
    'machine_shoulder_press': "Sit tall in the machine with the handles beside your shoulders. Press them up until your arms are straight, then lower them back to shoulder height. Keep your back against the pad and your feet flat.",
    'cable_lateral_raise': "Stand side-on to a low cable and take the handle in your far hand, so the cable crosses in front of your body. Raise your arm out to the side until it is level with your shoulder, then lower it slowly. Lead with your elbow, not your hand.",
    'shrug': "Stand tall with a dumbbell at each side, arms straight. Lift your shoulders straight up toward your ears, hold for a moment, then lower them all the way. Keep your arms straight; only your shoulders move.",
    't_bar_row': "Straddle the bar, hinge forward with your back flat and take the handle under the loaded end. Pull it up to your chest, then lower it until your arms are straight. Keep your torso still and your chest up.",
    'chest_supported_row': "Lie face down on an incline bench with a dumbbell hanging from each hand. Pull them up beside your ribs, then lower them until your arms are straight. Keep your chest on the pad the whole set.",
    'straight_arm_pulldown': "Stand facing a high cable, hinge slightly forward and hold the bar at arm's length above your head. Keeping your arms straight, pull the bar down in an arc to your thighs, then let it rise again. Think of driving your hands down with your lats.",
    'dumbbell_curl': "Stand tall with a dumbbell at each side, palms facing in. Curl them up, turning your palms to face you as they rise, then lower them all the way. Keep your elbows pinned to your sides.",
    'preacher_curl': "Sit at the preacher bench with the backs of your upper arms on the pad, holding the bar with an underhand grip. Curl it up toward your shoulders, then lower it until your arms are nearly straight. Keep your arms on the pad the whole way.",
    'incline_dumbbell_curl': "Lie back on an incline bench with a dumbbell hanging from each hand, palms forward. Curl them up toward your shoulders without moving your upper arms, then lower them all the way. Let your arms hang straight down at the bottom.",
    'cable_curl': "Stand facing a low cable holding a straight bar with an underhand grip at your thighs. Curl it up to your shoulders, then lower it until your arms are straight. Keep your elbows at your sides.",
    'skullcrusher': "Lie on a flat bench holding the bar over your shoulders with straight arms. Bend your elbows to lower the bar toward your forehead, then straighten your arms to lift it back. Keep your upper arms still and pointing up.",
    'front_squat': "Rest the bar on the front of your shoulders with your elbows high, feet a little wider than your hips. Sit down until your hips pass your knees, then stand back up. Keep your elbows up and your chest tall.",
    'hack_squat': "Stand on the platform with your back against the pad and your shoulders under the pads, feet hip width. Bend your knees to lower the sled until your thighs are level, then push back up. Keep your back flat against the pad.",
    'lunge': "Stand in a long split stance with a dumbbell at each side, your back heel up. Lower your back knee toward the floor until your front thigh is level, then push back up. Keep your front knee over your foot and your chest tall.",
    'hip_thrust': "Sit with your upper back against a bench and the bar across your hips, feet flat. Drive your hips up until your body is straight from shoulders to knees, then lower them. Squeeze your glutes at the top and keep your chin tucked.",
    'seated_calf_raise': "Sit with the balls of your feet on the block and the pad on your lower thighs. Let your heels drop as low as they go, then rise as high as you can. Pause at the top before lowering.",
    'hip_abduction': "Sit in the machine with your back against the pad and the pads on the outside of your knees. Press your knees apart as far as you can, then let them come back together slowly. Keep your hips on the seat.",
    'hip_adduction': "Sit in the machine with your back against the pad and the pads on the inside of your knees, legs apart. Squeeze your knees together, then let them open back out slowly. Keep your hips on the seat.",
    'back_extension': "Set your hips on the pad with your ankles under the roller and your body in a straight line. Bend at the hips to lower your chest toward the floor, then lift back up until you are straight again. Stop in line with your legs; do not arch past it.",
    'cable_crunch': "Kneel facing a high cable and hold the rope beside your head. Curl your chest down toward your knees by bending your spine, then rise back up. Keep your hips still; only your trunk bends.",
    'goblet_squat': "Hold a dumbbell upright against your chest by its top end, feet a little wider than your hips. Sit down between your knees until your hips pass them, then stand back up. Keep your elbows inside your knees and your chest tall.",
    'dumbbell_fly': "Lie on a flat bench with the dumbbells held above your chest, palms facing each other and elbows soft. Open your arms out to the sides until the dumbbells are level with your chest, then sweep them back together. Keep the same bend in your elbows the whole way.",
    'seated_leg_curl': "Sit in the machine with the pad on top of your thighs and the roller behind your ankles, legs straight. Bend your knees to pull the roller down and under the seat, then let it come back slowly. Keep your hips down on the seat.",
    'single_leg_deadlift': "Stand on one leg holding a dumbbell in the opposite hand, knee soft. Push your hips back and tip forward as the free leg rises behind you, until your body is nearly level and the dumbbell hangs below your shoulder, then stand back up. Keep your hips square to the floor and your free arm out for balance.",
    'single_leg_calf_raise': "Stand on one foot on the edge of a step, a dumbbell in the hand on that side and the other hand on a post or wall. Hook your free foot behind your ankle and let your heel drop below the step, then rise as high as you can onto your toes. Pause at the top before lowering.",
    'single_arm_rear_delt_fly': "Hinge forward with a flat back and rest your free hand on your thigh, a dumbbell hanging from the other. Sweep that arm out to the side until it is level with your back, then lower it. Keep a soft bend in your elbow and your chest still.",
    'single_arm_cable_rear_delt_fly': "Stand side-on to a cable set at shoulder height, hold the machine's upright with your near hand and take the handle in your far hand, arm across your chest. Pull your arm out wide until it is in line with your body, then let it cross back. Keep your elbow soft and your chest still.",
    'single_arm_lateral_raise': "Stand tall with a dumbbell in one hand and your free hand on your hip. Raise the dumbbell out to the side until your arm is level with your shoulder, elbow slightly bent, then lower it slowly. Lead with your elbow and keep your body from leaning.",
    'single_arm_cable_lateral_raise': "Stand side-on to a low cable, hold the machine's upright with your near hand and take the handle in your far hand, so the cable crosses in front of your body. Lean away a little and raise your arm out to the side until it is level with your shoulder, then lower it slowly. Lead with your elbow, not your hand.",
    'single_arm_cable_curl': "Face a low cable holding the handle in one hand, palm forward, your free hand on your hip. Curl the handle up to your shoulder, then lower it until your arm is straight. Keep your elbow at your side.",
    'single_arm_dumbbell_curl': "Stand tall with a dumbbell in one hand, palm facing in, and your free hand on your hip. Curl it up, turning your palm to face you as it rises, then lower it all the way. Keep your elbow pinned to your side.",
    'push_up': "Set your hands under your shoulders with your body straight from heels to head. Lower your chest to the floor, then push back up. Keep your hips in line, neither sagging nor piking.",
    'pull_up': "Hang from the bar with an overhand grip, hands wider than your shoulders. Pull until your chin clears the bar, then lower to a full hang. Lead with your chest and keep your legs still.",
    'chin_up': "Hang from the bar with an underhand grip, hands about shoulder width apart. Pull until your chin clears the bar, then lower to a full hang. Drive your elbows down toward your ribs.",
    'dip': "Support yourself on parallel bars with straight arms. Lean your chest slightly forward and bend your elbows until your upper arms are level, then press back up. Keep your shoulders down, away from your ears.",
    'muscle_up': "Hang from the bar with an overhand grip. Pull hard until your chest reaches the bar, roll your chest over it and press up to straight arms on top. Lower back down the same way.",
    'inverted_row': "Lie under a bar set at about waist height, grip it and straighten your body from heels to head. Pull your chest up to the bar, then lower until your arms are straight. Keep your body rigid like a plank.",
    'pistol_squat': "Stand on one leg with the other held straight out in front. Sit down on the standing leg as low as you can control, then stand back up. Keep your heel down and reach your arms forward for balance.",
    'handstand_press': "Kick up into a handstand with your hands shoulder width apart, your body straight from hands to heels. Bend your elbows to lower your head toward the floor between your hands, then press back to straight arms. Keep your body tight so it stays in one line.",
    'incline_push_up': "Set your hands on the edge of a sturdy bench, shoulder width apart, and walk your feet back until your body is straight. Lower your chest to the edge, then push back up. The higher the hands, the easier it gets.",
    'knee_push_up': "Kneel with your hands under your shoulders and walk them forward until your body is straight from knees to head. Lower your chest to the floor, then push back up. Keep your hips in line with your back.",
    'diamond_push_up': "Set up as for a push-up with your hands together under your chest, thumbs and first fingers touching. Lower your chest to your hands with your elbows close to your sides, then push back up. Keep your body straight from heels to head.",
    'archer_push_up': "Set your hands twice shoulder width apart in a push-up position. Lower your chest toward one hand while the other arm stays straight, then push back up and switch sides. Most of the weight goes to the bending arm.",
    'pike_push_up': "Start in a push-up and walk your feet in until your hips are high and your body makes an upside-down V. Bend your elbows to lower the top of your head toward the floor in front of your hands, then press back up. Keep your hips high over your hands.",
    'elevated_pike_push_up': "Put your feet on a box or bench and walk your hands back until your hips are high over your shoulders, your body bent at the hips. Bend your elbows to lower the top of your head toward the floor in front of your hands, then press back up. The higher the box, the more of your weight your arms carry.",
    'wall_handstand_push_up': "Kick up into a handstand with your heels against a wall, hands about shoulder width and a hand's length from it. Bend your elbows to lower the top of your head toward the floor, then press back up to straight arms. Keep your body tight and your elbows pointing forward, not out.",
    'scapular_pull_up': "Hang from the bar with straight arms, shoulders up by your ears. Pull your shoulder blades down and together so your body rises a few centimeters, then let them rise again. Your elbows stay straight the whole time.",
    'negative_pull_up': "Jump or step up so your chin is over the bar. Lower yourself as slowly as you can, taking three to five seconds, until your arms are straight. Step back up and repeat rather than pulling up.",
    'l_sit_pull_up': "Hang from the bar and lift your legs straight out in front until they are level with your hips. Hold them there as you pull your chin over the bar, then lower to a full hang. Keep your legs straight and your toes pointed.",
    'archer_pull_up': "Hang from the bar with your hands twice shoulder width apart. Pull your chin toward one hand while the other arm straightens out along the bar, then lower and switch sides. Keep the straight arm long, as a guide.",
    'bench_dip': "Sit on the edge of a bench, hands beside your hips, and slide forward until your hips are off it, legs out in front. Bend your elbows to lower your hips until your upper arms are level, then press back up. Keep your back close to the bench.",
    'ring_dip': "Support yourself on the rings with straight arms, the rings close to your sides. Lean slightly forward and bend your elbows until your upper arms are level, then press back up. Hold the rings steady and turn them out a little at the top.",
    'bodyweight_squat': "Stand with your feet a little wider than your hips, arms out in front. Sit down until your hips pass your knees, then stand back up. Keep your heels down and your chest tall.",
    'bulgarian_split_squat': "Stand a long stride in front of a bench and rest the top of your back foot on it. Lower your back knee toward the floor until your front thigh is level, then push back up through your front foot. Hold dumbbells at your sides to add weight.",
    'shrimp_squat': "Stand on one leg and bend the other knee so that foot rises behind you. Lower until the back knee touches the floor, then stand back up on the front leg. Lean forward and reach both arms out for balance.",
    'glute_bridge': "Lie on your back with your knees bent and your feet flat near your hips. Drive your hips up until your body is straight from shoulders to knees, then lower them. Squeeze your glutes at the top.",
    'nordic_curl': "Kneel on a pad with your ankles held down by a partner or a bar. Lower your body forward as slowly as you can, straight from knees to head, and catch yourself on your hands. Push off lightly and pull back up with your hamstrings.",
    'hanging_knee_raise': "Hang from the bar with straight arms. Bring your knees up toward your chest until your thighs pass level, then lower them under control. Keep your body from swinging.",
    'hanging_leg_raise': "Hang from the bar with straight arms and your legs together. Lift your straight legs until they are level with your hips, then lower them under control. Keep your body from swinging.",
    'toes_to_bar': "Hang from the bar with straight arms. Lift your straight legs all the way up until your toes touch the bar between your hands, then lower them under control. Press the bar down toward your hips to help.",
    'ab_wheel_rollout': "Kneel and hold the wheel on the floor under your shoulders. Roll it forward as far as you can while keeping your back flat, then pull it back to your knees. Keep your hips from sagging.",
    'one_arm_push_up': "Set your feet wide and one hand on the floor under your chest, your free hand on your hip. Lower your chest toward the hand, letting your shoulders turn a little toward it, then push back up. Keep your body straight from heels to head.",
    'one_arm_pull_up': "Hang from the bar by one hand, palm facing you, your free arm relaxed. Pull until your chin is beside your hand, then lower to a full hang. Keep your body tight so it turns as little as it can.",
    'side_plank': "Lie on your side with your elbow under your shoulder and your legs straight, feet stacked. Lift your hips until your body is straight from ankles to head, your top hand on your hip, and hold. Keep your hips from sagging toward the floor.",
    'wall_sit': "Stand with your back against a wall and walk your feet out a step. Slide down until your thighs are level and your knees are over your ankles, your hands resting on your thighs, and hold. Keep your back flat on the wall.",
    'dead_hang': "Hang from the bar with an overhand grip, hands a little wider than your shoulders and arms straight. Let your shoulders rise toward your ears and your body hang long, and hold. Keep your legs together and still.",
    'flexed_arm_hang': "Grip the bar with your palms facing you and jump or pull up until your chin is over it. Hold there with your elbows bent and your chest close to the bar. Keep your legs still and your shoulders down.",
    'l_sit': "Sit between two low bars or parallettes and grip them beside your hips. Press down until your arms are straight and your hips lift, then raise your straight legs until they are level, and hold. Keep your shoulders pushed down and your toes pointed.",
    'hollow_hold': "Lie on your back with your arms overhead. Press your lower back into the floor, then lift your shoulders, arms and straight legs a hand's width off it, and hold. Keep your lower back down the whole time.",
    'superman_hold': "Lie face down with your arms stretched overhead. Lift your arms, chest and straight legs off the floor together, and hold. Keep your neck long and look at the floor.",
    'wall_handstand_hold': "Kick up into a handstand with your heels against a wall, hands about shoulder width and a hand's length from it. Push the floor away so your arms are straight and your shoulders reach toward your ears, and hold. Keep your body tight and your ribs in.",
    'glute_bridge_hold': "Lie on your back with your knees bent and your feet flat near your hips. Drive your hips up until your body is straight from shoulders to knees, and hold. Squeeze your glutes the whole time.",
    'plank': "Set your forearms flat on the floor with your elbows under your shoulders, and come up onto your toes so your body is in one line from heels to head. Hold it, squeezing your glutes and bracing your stomach. Stop when your hips start to sag or pike. A plate on your back adds weight.",
  };

  /// How [id] is done: its base move's text, plus what its weighted or
  /// assisted gear changes; null for an exercise with none.
  static String? of(String id) {
    final core = id
        .replaceFirst(RegExp('^weighted_'), '')
        .replaceFirst(RegExp('^assisted_'), '');
    final text = _base[core];
    if (text == null) return null;
    if (id.startsWith('weighted_')) {
      return '$text ${switch (core) {
        'push_up' => 'A plate rests on your back for added load.',
        'inverted_row' => 'A plate rests on your stomach for added load.',
        'pistol_squat' => 'Hold a dumbbell at your chest for added load.',
        _ => 'A belt around your hips carries a plate for added load.',
      }}';
    }
    if (id.startsWith('assisted_')) {
      return '$text ${switch (core) {
        'push_up' => 'Putting your hands on a box makes it lighter.',
        'inverted_row' => 'Bending your knees with your feet flat makes it lighter.',
        'pistol_squat' => 'Hold a post in front of you for support.',
        _ => 'A band under your knees takes some of your weight.',
      }}';
    }
    return text;
  }

  /// [text] split into its sentences, each ending in its punctuation; joined
  /// with single spaces they give [text] back.
  static List<String> steps(String text) =>
      text.split(RegExp(r'(?<=[.!?]) (?=[A-Z])'));
}
