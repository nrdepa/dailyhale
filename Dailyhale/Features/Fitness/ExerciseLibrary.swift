import Foundation
import HealthKit

nonisolated enum WorkoutKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case strength, cardio, hiit, yoga, pilates, mobility, walk

    var id: String { rawValue }

    var title: String {
        switch self {
        case .strength: "Strength"
        case .cardio: "Cardio"
        case .hiit: "HIIT"
        case .yoga: "Yoga"
        case .pilates: "Pilates"
        case .mobility: "Mobility"
        case .walk: "Walk"
        }
    }

    var symbol: String {
        switch self {
        case .strength: "figure.strengthtraining.traditional"
        case .cardio: "figure.run"
        case .hiit: "figure.highintensity.intervaltraining"
        case .yoga: "figure.yoga"
        case .pilates: "figure.pilates"
        case .mobility: "figure.flexibility"
        case .walk: "figure.walk"
        }
    }

    var healthType: HKWorkoutActivityType {
        switch self {
        case .strength: .traditionalStrengthTraining
        case .cardio: .mixedCardio
        case .hiit: .highIntensityIntervalTraining
        case .yoga: .yoga
        case .pilates: .pilates
        case .mobility: .flexibility
        case .walk: .walking
        }
    }
}

nonisolated enum Equipment: String, Codable, CaseIterable, Identifiable, Sendable {
    case barbell, dumbbell, cable, machine, smith, bench, kettlebell, pullUpBar, treadmill, bike, elliptical, rower, band, mat, bodyweight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .barbell: "Barbell"
        case .dumbbell: "Dumbbells"
        case .cable: "Cable Machine"
        case .machine: "Weight Machines"
        case .smith: "Smith Machine"
        case .bench: "Bench"
        case .kettlebell: "Kettlebell"
        case .pullUpBar: "Pull-Up Bar"
        case .treadmill: "Treadmill"
        case .bike: "Stationary Bike"
        case .elliptical: "Elliptical"
        case .rower: "Rowing Machine"
        case .band: "Resistance Band"
        case .mat: "Yoga Mat"
        case .bodyweight: "Bodyweight"
        }
    }

    var symbol: String {
        switch self {
        case .barbell, .smith: "figure.strengthtraining.traditional"
        case .dumbbell: "dumbbell.fill"
        case .cable, .machine: "figure.strengthtraining.functional"
        case .bench: "bed.double.fill"
        case .kettlebell: "figure.cross.training"
        case .pullUpBar: "figure.climbing"
        case .treadmill: "figure.run"
        case .bike: "figure.indoor.cycle"
        case .elliptical: "figure.elliptical"
        case .rower: "figure.rower"
        case .band: "figure.strengthtraining.functional"
        case .mat: "figure.yoga"
        case .bodyweight: "figure.core.training"
        }
    }

    /// What the equipment is and how to set it up safely.
    var guide: String {
        switch self {
        case .barbell: "A 20 kg (45 lb) Olympic bar loaded with plates. Always use collars so plates can't slide, load both sides evenly, and set safety pins or spotter arms just below your lowest point."
        case .dumbbell: "Free weights you hold in each hand. Pick a weight you can lift for every rep with good form, and keep your wrists straight. Lift them off the rack with your legs, not your back."
        case .cable: "A pulley tower with an adjustable weight stack. Set the pulley height with the pin, choose an attachment (rope, bar or handle), then select the weight with the stack pin before you start."
        case .machine: "Selectorized machines guide the movement for you. Adjust the seat so the machine's pivot lines up with your joint (knee or shoulder), set the weight pin, and move with control both ways."
        case .smith: "A barbell fixed on rails. Twist the bar to unhook and rehook it at any point, and set the safety stops first. It's stable, but the fixed path means foot placement matters."
        case .bench: "Flat, incline or decline. Lock the adjustment pins fully, keep five points of contact (head, upper back, hips, both feet) and ask for a spotter on heavy presses."
        case .kettlebell: "A cast-iron ball with a handle. Swings and cleans come from the hips, not the arms. Start light and grip the handle firmly with a neutral wrist."
        case .pullUpBar: "A fixed overhead bar for pull-ups, chin-ups and hanging core work. Use an assisted machine or a resistance band looped over the bar if you can't do a full rep yet."
        case .treadmill: "Clip the safety key to your clothing, start slowly, and stand on the side rails while the belt gets going. Use a 1 percent incline to mimic outdoor running."
        case .bike: "Set the saddle so your knee is slightly bent at the bottom of the pedal stroke and the handlebars so your back stays neutral. Resistance should let you keep 70 to 100 RPM."
        case .elliptical: "Low-impact cardio. Keep your feet flat on the pedals, stand tall, and use the moving handles to involve your upper body. Increase resistance before speed."
        case .rower: "Strap your feet in with the strap across the widest part of the shoe. Each stroke is legs, then back, then arms, and the reverse on the way back. Damper 3 to 5 suits most people."
        case .band: "Elastic bands add resistance anywhere. Check for tears before use, anchor them securely, and control the return so they don't snap back."
        case .mat: "A non-slip surface for yoga, Pilates, core and stretching. Place it on a flat floor with space around you."
        case .bodyweight: "No equipment needed. Progress by adding reps, slowing the tempo, or moving to a harder variation."
        }
    }
}

nonisolated struct Exercise: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var kind: WorkoutKind
    var equipment: Equipment
    var muscles: String
    var steps: [String]
    var tips: String
    var sets: Int
    var reps: String
    var restSeconds: Int
    /// Metabolic equivalent, used to estimate calories.
    var met: Double

    var symbol: String { kind == .strength ? equipment.symbol : kind.symbol }
}

/// Dailyhale's exercise catalog. Instructions follow common strength and conditioning practice.
nonisolated enum ExerciseLibrary {
    static let all: [Exercise] = [
        // Barbell
        Exercise(id: "back-squat", name: "Barbell Back Squat", kind: .strength, equipment: .barbell, muscles: "Quads, glutes, core",
                 steps: ["Set the bar in a rack at upper-chest height and the safeties just below squat depth.",
                         "Step under, rest the bar on your upper back, grip just outside your shoulders and stand to unrack.",
                         "Feet shoulder-width, toes slightly out. Brace your core with a deep breath.",
                         "Sit down and back until thighs are at least parallel, knees tracking over your toes.",
                         "Drive up through your whole foot to stand, then exhale."],
                 tips: "Keep your chest up and heels down. If your lower back rounds at the bottom, stop a little higher.",
                 sets: 4, reps: "6-8", restSeconds: 150, met: 6),
        Exercise(id: "bench-press", name: "Barbell Bench Press", kind: .strength, equipment: .barbell, muscles: "Chest, triceps, front shoulders",
                 steps: ["Lie on a flat bench with eyes under the bar and feet flat on the floor.",
                         "Grip slightly wider than shoulders, squeeze your shoulder blades together and unrack.",
                         "Lower the bar with control to the middle of your chest, elbows at about 45 degrees.",
                         "Press up and slightly back to lockout over your shoulders."],
                 tips: "Use a spotter or safety arms for heavy sets. Keep your glutes on the bench.",
                 sets: 4, reps: "6-10", restSeconds: 120, met: 5),
        Exercise(id: "deadlift", name: "Deadlift", kind: .strength, equipment: .barbell, muscles: "Hamstrings, glutes, back",
                 steps: ["Stand with mid-foot under the bar, feet hip-width.",
                         "Hinge and grip just outside your legs. Shins touch the bar.",
                         "Flatten your back, pull your chest up and take the slack out of the bar.",
                         "Push the floor away, keeping the bar against your legs, until you stand tall.",
                         "Hinge at the hips to lower it back down."],
                 tips: "Never round your lower back. Start light and master the hip hinge first.",
                 sets: 3, reps: "5", restSeconds: 180, met: 6),
        Exercise(id: "overhead-press", name: "Overhead Press", kind: .strength, equipment: .barbell, muscles: "Shoulders, triceps, core",
                 steps: ["Unrack the bar at collarbone height, hands just outside shoulders.",
                         "Squeeze glutes and brace. Tuck your chin slightly.",
                         "Press straight up, moving your head back so the bar passes close to your face.",
                         "Finish with the bar over mid-foot and arms locked, then lower to your collarbone."],
                 tips: "Don't lean back. If you need to, the weight is too heavy.", sets: 3, reps: "6-8", restSeconds: 120, met: 5),
        Exercise(id: "barbell-row", name: "Barbell Row", kind: .strength, equipment: .barbell, muscles: "Upper back, lats, biceps",
                 steps: ["Hold the bar with an overhand grip, hinge forward to about 45 degrees with soft knees.",
                         "Pull the bar to your lower ribs, driving elbows back.",
                         "Pause, then lower with control."], tips: "Keep your back flat and avoid using momentum.",
                 sets: 3, reps: "8-10", restSeconds: 90, met: 5),
        Exercise(id: "hip-thrust", name: "Barbell Hip Thrust", kind: .strength, equipment: .bench, muscles: "Glutes, hamstrings",
                 steps: ["Sit with your upper back against a bench and a padded bar across your hips.",
                         "Feet flat, about hip-width, knees bent.",
                         "Drive through your heels to lift your hips until your body is straight from shoulders to knees.",
                         "Squeeze your glutes for a second at the top, then lower."], tips: "Keep your chin tucked and ribs down.",
                 sets: 3, reps: "10-12", restSeconds: 90, met: 5),
        // Dumbbells
        Exercise(id: "db-bench", name: "Dumbbell Bench Press", kind: .strength, equipment: .dumbbell, muscles: "Chest, triceps, shoulders",
                 steps: ["Sit on a bench with dumbbells on your thighs, then lie back and bring them to chest level.",
                         "Press up until arms are straight with the weights over your chest.",
                         "Lower slowly until elbows are just below the bench."], tips: "Lower one at a time to your thighs when you finish.",
                 sets: 3, reps: "8-12", restSeconds: 90, met: 5),
        Exercise(id: "db-row", name: "One-Arm Dumbbell Row", kind: .strength, equipment: .dumbbell, muscles: "Lats, upper back, biceps",
                 steps: ["Place one knee and hand on a bench, back flat.",
                         "Hold a dumbbell in the other hand, arm straight.",
                         "Row it toward your hip, elbow close to your body.",
                         "Lower with control. Finish all reps, then switch sides."], tips: "Don't twist your torso to lift the weight.",
                 sets: 3, reps: "10-12", restSeconds: 60, met: 4.5),
        Exercise(id: "goblet-squat", name: "Goblet Squat", kind: .strength, equipment: .dumbbell, muscles: "Quads, glutes, core",
                 steps: ["Hold one dumbbell vertically at your chest with both hands.",
                         "Feet slightly wider than hips, toes out a little.",
                         "Squat down between your knees, elbows inside your knees.",
                         "Stand up by driving through your heels."], tips: "A great way to learn the squat before using a barbell.",
                 sets: 3, reps: "10-12", restSeconds: 75, met: 5),
        Exercise(id: "rdl", name: "Dumbbell Romanian Deadlift", kind: .strength, equipment: .dumbbell, muscles: "Hamstrings, glutes",
                 steps: ["Stand tall with dumbbells in front of your thighs.",
                         "Push your hips back with a slight knee bend, sliding the weights down your legs.",
                         "Stop when you feel a stretch in your hamstrings, around mid-shin.",
                         "Drive your hips forward to stand."], tips: "Your back stays flat the whole time.", sets: 3, reps: "10-12", restSeconds: 75, met: 5),
        Exercise(id: "db-shoulder-press", name: "Seated Dumbbell Shoulder Press", kind: .strength, equipment: .dumbbell, muscles: "Shoulders, triceps",
                 steps: ["Sit on an upright bench with dumbbells at shoulder height, palms forward.",
                         "Press up until arms are straight.", "Lower back to shoulder height with control."],
                 tips: "Keep your back against the pad.", sets: 3, reps: "8-12", restSeconds: 75, met: 4.5),
        Exercise(id: "lateral-raise", name: "Lateral Raise", kind: .strength, equipment: .dumbbell, muscles: "Side shoulders",
                 steps: ["Stand with light dumbbells at your sides.", "Raise them out to the side to shoulder height with a slight elbow bend.",
                         "Lower slowly."], tips: "Use light weights. Lead with your elbows, not your hands.", sets: 3, reps: "12-15", restSeconds: 45, met: 3.5),
        Exercise(id: "db-curl", name: "Dumbbell Biceps Curl", kind: .strength, equipment: .dumbbell, muscles: "Biceps",
                 steps: ["Stand with dumbbells at your sides, palms forward.", "Curl up while keeping elbows pinned to your sides.", "Lower slowly."],
                 tips: "Avoid swinging. Slow lowering builds more strength.", sets: 3, reps: "10-12", restSeconds: 45, met: 3.5),
        Exercise(id: "walking-lunge", name: "Walking Lunge", kind: .strength, equipment: .dumbbell, muscles: "Quads, glutes",
                 steps: ["Hold dumbbells at your sides.", "Step forward and lower until both knees are about 90 degrees.",
                         "Push through the front heel and bring the back leg forward into the next lunge."],
                 tips: "Keep your torso upright and front knee over your ankle.", sets: 3, reps: "10 per leg", restSeconds: 75, met: 5),
        // Cable and machines
        Exercise(id: "lat-pulldown", name: "Lat Pulldown", kind: .strength, equipment: .cable, muscles: "Lats, biceps",
                 steps: ["Adjust the thigh pad so your legs are locked in.", "Grip the bar wider than shoulders.",
                         "Lean back slightly and pull the bar to your upper chest, elbows down and back.", "Return slowly until arms are straight."],
                 tips: "Don't pull behind your neck.", sets: 3, reps: "10-12", restSeconds: 75, met: 4.5),
        Exercise(id: "seated-cable-row", name: "Seated Cable Row", kind: .strength, equipment: .cable, muscles: "Mid back, lats, biceps",
                 steps: ["Sit with feet on the platform and knees slightly bent, holding the V handle.",
                         "Sit tall and pull the handle to your stomach, squeezing shoulder blades together.", "Extend your arms slowly."],
                 tips: "Keep your torso still. Don't rock back and forth.", sets: 3, reps: "10-12", restSeconds: 75, met: 4.5),
        Exercise(id: "triceps-pushdown", name: "Triceps Pushdown", kind: .strength, equipment: .cable, muscles: "Triceps",
                 steps: ["Set the pulley high with a rope or bar.", "Elbows tucked at your sides, push down until arms are straight.",
                         "Let it rise slowly to about chest height."], tips: "Only your forearms should move.", sets: 3, reps: "12-15", restSeconds: 45, met: 3.5),
        Exercise(id: "face-pull", name: "Face Pull", kind: .strength, equipment: .cable, muscles: "Rear shoulders, upper back",
                 steps: ["Set a rope at upper-chest height.", "Pull toward your face, separating the rope ends beside your ears.",
                         "Pause, then return slowly."], tips: "Great for shoulder health. Keep it light.", sets: 3, reps: "15", restSeconds: 45, met: 3.5),
        Exercise(id: "leg-press", name: "Leg Press", kind: .strength, equipment: .machine, muscles: "Quads, glutes",
                 steps: ["Sit with your back flat on the pad and feet hip-width on the platform.", "Release the safety handles.",
                         "Lower the platform until knees reach about 90 degrees.", "Press back up without locking your knees.", "Reset the safeties when done."],
                 tips: "Keep your lower back on the pad.", sets: 3, reps: "10-12", restSeconds: 90, met: 5),
        Exercise(id: "leg-curl", name: "Leg Curl", kind: .strength, equipment: .machine, muscles: "Hamstrings",
                 steps: ["Adjust the pad so it sits just above your heels.", "Curl your heels toward your glutes.", "Lower slowly."],
                 tips: "Line your knee up with the machine's pivot.", sets: 3, reps: "10-12", restSeconds: 60, met: 4),
        Exercise(id: "leg-extension", name: "Leg Extension", kind: .strength, equipment: .machine, muscles: "Quads",
                 steps: ["Set the back pad so your knees line up with the pivot and the roller sits on your lower shins.",
                         "Straighten your legs, pause, then lower slowly."], tips: "Avoid kicking the weight up.", sets: 3, reps: "12-15", restSeconds: 60, met: 4),
        Exercise(id: "chest-press-machine", name: "Machine Chest Press", kind: .strength, equipment: .machine, muscles: "Chest, triceps",
                 steps: ["Set the seat so the handles are at mid-chest.", "Press forward until arms are straight.", "Return with control."],
                 tips: "A safe way to train chest without a spotter.", sets: 3, reps: "10-12", restSeconds: 75, met: 4.5),
        Exercise(id: "smith-squat", name: "Smith Machine Squat", kind: .strength, equipment: .smith, muscles: "Quads, glutes",
                 steps: ["Set the safety stops just below squat depth.", "Place the bar on your upper back and twist to unhook.",
                         "Feet slightly in front of the bar, squat down to parallel.", "Stand up and twist to rehook."],
                 tips: "Placing feet forward keeps your knees comfortable.", sets: 3, reps: "8-12", restSeconds: 90, met: 5),
        // Bodyweight and kettlebell
        Exercise(id: "push-up", name: "Push-Up", kind: .strength, equipment: .bodyweight, muscles: "Chest, triceps, core",
                 steps: ["Hands under shoulders, body straight from head to heels.", "Lower your chest to a fist's height from the floor.",
                         "Push back up."], tips: "Do them on your knees or against a bench to make them easier.", sets: 3, reps: "8-15", restSeconds: 60, met: 4),
        Exercise(id: "pull-up", name: "Pull-Up", kind: .strength, equipment: .pullUpBar, muscles: "Lats, biceps",
                 steps: ["Hang with hands slightly wider than shoulders, palms away.", "Pull until your chin passes the bar.", "Lower to a full hang."],
                 tips: "Use a band or assisted machine until you can do 5 clean reps.", sets: 3, reps: "5-8", restSeconds: 90, met: 5),
        Exercise(id: "plank", name: "Plank", kind: .strength, equipment: .mat, muscles: "Core",
                 steps: ["Forearms on the floor, elbows under shoulders.", "Lift your hips so your body is straight.", "Breathe and hold."],
                 tips: "Squeeze your glutes. Stop if your hips sag.", sets: 3, reps: "30-45 s", restSeconds: 45, met: 3.5),
        Exercise(id: "kb-swing", name: "Kettlebell Swing", kind: .hiit, equipment: .kettlebell, muscles: "Glutes, hamstrings, core",
                 steps: ["Stand with feet wider than hips, bell on the floor in front.", "Hike it back between your legs like a football snap.",
                         "Snap your hips forward to float the bell to chest height.", "Let it fall back and hinge into the next rep."],
                 tips: "It's a hip hinge, not a squat or a front raise.", sets: 4, reps: "15", restSeconds: 60, met: 9.8),
        Exercise(id: "burpee", name: "Burpee", kind: .hiit, equipment: .bodyweight, muscles: "Full body",
                 steps: ["Squat and place your hands on the floor.", "Jump your feet back to a plank.", "Jump feet back in and leap up."],
                 tips: "Step back instead of jumping to make it gentler on joints.", sets: 4, reps: "10", restSeconds: 45, met: 8),
        Exercise(id: "mountain-climber", name: "Mountain Climbers", kind: .hiit, equipment: .bodyweight, muscles: "Core, shoulders",
                 steps: ["Start in a high plank.", "Drive one knee toward your chest, then switch quickly."], tips: "Keep your hips level.",
                 sets: 4, reps: "30 s", restSeconds: 30, met: 8),
        Exercise(id: "glute-bridge", name: "Glute Bridge", kind: .strength, equipment: .mat, muscles: "Glutes, hamstrings",
                 steps: ["Lie on your back, knees bent, feet flat.", "Lift your hips until your body is straight from shoulders to knees.", "Lower slowly."],
                 tips: "Push through your heels.", sets: 3, reps: "15", restSeconds: 45, met: 3.5),
        Exercise(id: "band-pull-apart", name: "Band Pull-Apart", kind: .strength, equipment: .band, muscles: "Upper back, rear shoulders",
                 steps: ["Hold a band at shoulder height with arms straight.", "Pull it apart until it touches your chest.", "Return slowly."],
                 tips: "Keep shoulders down, away from your ears.", sets: 3, reps: "15-20", restSeconds: 30, met: 3),
        // Cardio machines
        Exercise(id: "treadmill-run", name: "Treadmill Run", kind: .cardio, equipment: .treadmill, muscles: "Heart, legs",
                 steps: ["Clip the safety key on and start at a walk for 3 minutes.", "Increase to an easy run where you can still talk.",
                         "Cool down with 3 minutes of walking."], tips: "Set a 1 percent incline.", sets: 1, reps: "20-30 min", restSeconds: 0, met: 9),
        Exercise(id: "incline-walk", name: "Incline Treadmill Walk", kind: .cardio, equipment: .treadmill, muscles: "Heart, glutes, calves",
                 steps: ["Set 8 to 12 percent incline and a brisk walking pace.", "Walk tall without holding the rails."],
                 tips: "A joint-friendly way to burn energy.", sets: 1, reps: "20-30 min", restSeconds: 0, met: 6),
        Exercise(id: "bike-intervals", name: "Bike Intervals", kind: .hiit, equipment: .bike, muscles: "Heart, quads",
                 steps: ["Warm up for 5 minutes at easy resistance.", "Ride hard for 30 seconds, then easy for 90 seconds.", "Repeat 8 times, then cool down."],
                 tips: "Hard should feel like 8 out of 10.", sets: 8, reps: "30 s hard", restSeconds: 90, met: 8.5),
        Exercise(id: "elliptical", name: "Elliptical", kind: .cardio, equipment: .elliptical, muscles: "Heart, legs, arms",
                 steps: ["Step on and grip the moving handles.", "Pedal at a steady, conversational pace.", "Raise resistance every 5 minutes."],
                 tips: "Stand tall and keep heels down.", sets: 1, reps: "20-30 min", restSeconds: 0, met: 5),
        Exercise(id: "rowing", name: "Rowing Machine", kind: .cardio, equipment: .rower, muscles: "Back, legs, heart",
                 steps: ["Strap in and grab the handle.", "Push with legs, swing your back, then pull to your lower ribs.",
                         "Return arms, then body, then bend your knees.", "Keep a steady 24 to 28 strokes per minute."],
                 tips: "Most of the power comes from your legs.", sets: 1, reps: "15-20 min", restSeconds: 0, met: 7),
        Exercise(id: "brisk-walk", name: "Brisk Walk", kind: .walk, equipment: .bodyweight, muscles: "Heart, legs",
                 steps: ["Walk at a pace that raises your breathing but still lets you talk.", "Swing your arms naturally."],
                 tips: "Aim for 7,000 to 10,000 steps a day.", sets: 1, reps: "30 min", restSeconds: 0, met: 4.3),
        // Yoga
        Exercise(id: "sun-salutation", name: "Sun Salutation (Surya Namaskar)", kind: .yoga, equipment: .mat, muscles: "Full body, flexibility",
                 steps: ["Stand in mountain pose, palms together.", "Inhale, reach up. Exhale, fold forward.", "Step back to plank, lower to the floor.",
                         "Inhale into cobra. Exhale to downward dog for 5 breaths.", "Step forward, fold, and rise back up."],
                 tips: "Move with your breath. Bend your knees as much as you need.", sets: 5, reps: "1 round", restSeconds: 15, met: 3.3),
        Exercise(id: "downward-dog", name: "Downward-Facing Dog", kind: .yoga, equipment: .mat, muscles: "Hamstrings, calves, shoulders",
                 steps: ["From hands and knees, tuck your toes and lift your hips.", "Press your chest toward your thighs.", "Hold for 5 slow breaths."],
                 tips: "Bend your knees to keep your back long.", sets: 3, reps: "5 breaths", restSeconds: 10, met: 2.5),
        Exercise(id: "warrior-two", name: "Warrior II", kind: .yoga, equipment: .mat, muscles: "Legs, hips",
                 steps: ["Step your feet wide. Turn the front foot out.", "Bend the front knee over the ankle.", "Arms out at shoulder height, gaze over the front hand."],
                 tips: "Keep your torso centered over your hips.", sets: 2, reps: "5 breaths each side", restSeconds: 10, met: 2.5),
        Exercise(id: "tree-pose", name: "Tree Pose", kind: .yoga, equipment: .mat, muscles: "Balance, ankles, core",
                 steps: ["Stand on one leg.", "Place the other foot on your calf or inner thigh, never on the knee.", "Hands at heart or overhead. Hold."],
                 tips: "Fix your gaze on one still point.", sets: 2, reps: "30 s each side", restSeconds: 10, met: 2.5),
        Exercise(id: "childs-pose", name: "Child's Pose", kind: .yoga, equipment: .mat, muscles: "Back, hips",
                 steps: ["Kneel and sit back on your heels.", "Fold forward and rest your forehead on the mat.", "Arms forward or by your sides. Breathe."],
                 tips: "A resting pose you can use any time.", sets: 1, reps: "1 min", restSeconds: 0, met: 2),
        Exercise(id: "cobra", name: "Cobra (Bhujangasana)", kind: .yoga, equipment: .mat, muscles: "Spine, chest",
                 steps: ["Lie face down, hands under shoulders.", "Press up gently, lifting your chest with elbows slightly bent.", "Hold for 3 breaths, then lower."],
                 tips: "Keep your hips on the floor and shoulders relaxed.", sets: 3, reps: "3 breaths", restSeconds: 10, met: 2.5),
        Exercise(id: "pigeon", name: "Pigeon Pose", kind: .yoga, equipment: .mat, muscles: "Hips, glutes",
                 steps: ["From downward dog, bring one knee behind the same wrist.", "Extend the back leg and lower your hips.", "Fold forward if comfortable."],
                 tips: "Put a block or folded blanket under your hip for support.", sets: 1, reps: "1 min each side", restSeconds: 10, met: 2.3),
        Exercise(id: "savasana", name: "Savasana", kind: .yoga, equipment: .mat, muscles: "Relaxation",
                 steps: ["Lie on your back, arms by your sides, palms up.", "Close your eyes and let your breath slow naturally."],
                 tips: "Stay still and let your whole body relax.", sets: 1, reps: "3-5 min", restSeconds: 0, met: 1.3),
        // Pilates and mobility
        Exercise(id: "hundred", name: "Pilates Hundred", kind: .pilates, equipment: .mat, muscles: "Core",
                 steps: ["Lie on your back, lift head and shoulders, legs in tabletop or extended.", "Pump your straight arms by your sides.",
                         "Inhale for 5 pumps, exhale for 5. Repeat 10 times."], tips: "Keep your lower back pressed into the mat.",
                 sets: 1, reps: "100 pumps", restSeconds: 30, met: 3),
        Exercise(id: "roll-up", name: "Pilates Roll-Up", kind: .pilates, equipment: .mat, muscles: "Core, spine",
                 steps: ["Lie flat with arms overhead.", "Peel up one vertebra at a time to reach for your toes.", "Roll back down slowly."],
                 tips: "Bend your knees if you can't roll up smoothly.", sets: 2, reps: "8", restSeconds: 30, met: 3),
        Exercise(id: "worlds-greatest", name: "World's Greatest Stretch", kind: .mobility, equipment: .bodyweight, muscles: "Hips, hamstrings, spine",
                 steps: ["Step into a deep lunge with hands on the floor.", "Drop your back knee if needed.", "Rotate and reach your inside arm to the ceiling.",
                         "Return and switch sides."], tips: "A great warm-up before any workout.", sets: 1, reps: "5 per side", restSeconds: 0, met: 2.5),
        // Home and minimal-equipment alternatives used when gym equipment isn't available.
        Exercise(id: "air-squat", name: "Bodyweight Squat", kind: .strength, equipment: .bodyweight, muscles: "Quads, glutes",
                 steps: ["Feet shoulder-width apart, arms forward.", "Sit back and down until thighs are parallel.", "Stand up through your heels."],
                 tips: "Slow down the lowering to make it harder.", sets: 3, reps: "15-20", restSeconds: 45, met: 5),
        Exercise(id: "kb-goblet-squat", name: "Kettlebell Goblet Squat", kind: .strength, equipment: .kettlebell, muscles: "Quads, glutes, core",
                 steps: ["Hold the kettlebell by its horns at your chest.", "Squat between your knees, chest tall.", "Drive up through your heels."],
                 tips: "Keep elbows inside your knees at the bottom.", sets: 3, reps: "10-12", restSeconds: 75, met: 5),
        Exercise(id: "bw-lunge", name: "Reverse Lunge", kind: .strength, equipment: .bodyweight, muscles: "Quads, glutes",
                 steps: ["Step one foot back and lower until both knees are about 90 degrees.", "Push through the front heel to return.", "Alternate legs."],
                 tips: "Stepping back is easier on the knees than stepping forward.", sets: 3, reps: "10 per leg", restSeconds: 60, met: 4.5),
        Exercise(id: "single-leg-rdl", name: "Single-Leg Romanian Deadlift", kind: .strength, equipment: .bodyweight, muscles: "Hamstrings, glutes, balance",
                 steps: ["Stand on one leg with a soft knee.", "Hinge forward, reaching the other leg back, until your body is level.", "Return to standing."],
                 tips: "Hold a wall at first for balance.", sets: 3, reps: "10 per leg", restSeconds: 45, met: 3.5),
        Exercise(id: "pike-push-up", name: "Pike Push-Up", kind: .strength, equipment: .bodyweight, muscles: "Shoulders, triceps",
                 steps: ["Start in downward dog with hips high.", "Bend your elbows to lower the top of your head toward the floor.", "Press back up."],
                 tips: "Raise your feet on a step to make it harder.", sets: 3, reps: "8-10", restSeconds: 60, met: 4),
        Exercise(id: "band-row", name: "Band Row", kind: .strength, equipment: .band, muscles: "Upper back, lats, biceps",
                 steps: ["Anchor a band at chest height or loop it around your feet.", "Pull the handles to your ribs, squeezing shoulder blades.", "Return slowly."],
                 tips: "Step farther back for more tension.", sets: 3, reps: "12-15", restSeconds: 45, met: 3.5),
        Exercise(id: "band-press", name: "Band Chest Press", kind: .strength, equipment: .band, muscles: "Chest, triceps",
                 steps: ["Anchor the band behind you at chest height.", "Press forward until arms are straight.", "Return with control."],
                 tips: "Stagger your stance for balance.", sets: 3, reps: "12-15", restSeconds: 45, met: 3.5),
        Exercise(id: "dead-bug", name: "Dead Bug", kind: .strength, equipment: .mat, muscles: "Core",
                 steps: ["Lie on your back, arms up, knees bent over hips.", "Lower the opposite arm and leg toward the floor.", "Return and switch sides."],
                 tips: "Keep your lower back pressed into the floor.", sets: 3, reps: "10 per side", restSeconds: 30, met: 3),
        Exercise(id: "jumping-jacks", name: "Jumping Jacks", kind: .hiit, equipment: .bodyweight, muscles: "Heart, full body",
                 steps: ["Jump feet out while raising arms overhead.", "Jump back to the start. Keep a steady rhythm."],
                 tips: "Step side to side for a low-impact version.", sets: 3, reps: "45 s", restSeconds: 20, met: 8),
        Exercise(id: "high-knees", name: "High Knees", kind: .hiit, equipment: .bodyweight, muscles: "Heart, hip flexors",
                 steps: ["Run in place, driving knees to hip height.", "Pump your arms."], tips: "March in place to make it easier.",
                 sets: 3, reps: "30 s", restSeconds: 30, met: 8),
        Exercise(id: "cat-cow", name: "Cat-Cow", kind: .mobility, equipment: .mat, muscles: "Spine",
                 steps: ["On hands and knees, inhale and arch your back, lifting your chest.", "Exhale and round your spine, tucking your chin."],
                 tips: "Move slowly with your breath.", sets: 1, reps: "10", restSeconds: 0, met: 2),
    ]

    static let byID: [String: Exercise] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// Movement patterns, each ordered from most to least equipment, used to swap in an exercise the user can do.
    static let patterns: [[String]] = [
        ["back-squat", "smith-squat", "leg-press", "goblet-squat", "kb-goblet-squat", "air-squat"],
        ["deadlift", "rdl", "kb-swing", "single-leg-rdl"],
        ["hip-thrust", "glute-bridge"],
        ["walking-lunge", "bw-lunge"],
        ["bench-press", "db-bench", "chest-press-machine", "band-press", "push-up"],
        ["overhead-press", "db-shoulder-press", "pike-push-up"],
        ["barbell-row", "db-row", "seated-cable-row", "band-row"],
        ["pull-up", "lat-pulldown", "band-row"],
        ["leg-curl", "single-leg-rdl"],
        ["leg-extension", "air-squat"],
        ["lateral-raise", "band-pull-apart"],
        ["face-pull", "band-pull-apart"],
        ["triceps-pushdown", "push-up"],
        ["db-curl", "band-row"],
        ["treadmill-run", "elliptical", "rowing", "brisk-walk"],
        ["incline-walk", "elliptical", "brisk-walk"],
        ["bike-intervals", "rowing", "high-knees", "jumping-jacks"],
        ["rowing", "elliptical", "jumping-jacks"],
        ["kb-swing", "burpee"],
        ["plank", "dead-bug"],
    ]

    /// Equipment everyone has: the floor and their own body.
    static let alwaysAvailable: Set<Equipment> = [.bodyweight, .mat]

    /// The exercise to do instead of `id` with the given equipment, or nil if there's no reasonable swap.
    static func substitute(_ id: String, available: Set<Equipment>) -> String? {
        let have = available.union(alwaysAvailable)
        guard let exercise = byID[id] else { return nil }
        func usable(_ e: Exercise) -> Bool {
            // A hip thrust needs a bench and a barbell.
            if e.id == "hip-thrust" { return have.contains(.bench) && have.contains(.barbell) }
            return have.contains(e.equipment)
        }
        if usable(exercise) { return id }
        for pattern in patterns where pattern.contains(id) {
            if let swap = pattern.first(where: { byID[$0].map(usable) ?? false }) { return swap }
        }
        return nil
    }

    static func exercises(for equipment: Equipment) -> [Exercise] { all.filter { $0.equipment == equipment } }
}
