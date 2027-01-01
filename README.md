# 🧠 Adaptive Planner & Wellness Journal

A cross-platform Flutter app that plans your day around how you actually feel. An LLM breaks your tasks into subtasks, reads the mood in your journal, and re-orders your to-do list around your energy, deadlines and past habits.

Built as my Final Year Project (Jun to Dec 2025) for my BSc in Computer Science (Cloud Computing) at INTI International University.

<!-- Demo GIF goes here: docs/demo.gif -->

## ✨ Features

- **AI task breakdown:** describe a task and the app splits it into small, doable subtasks.
- **Mood-aware prioritisation:** tasks are re-ranked using your mood, energy, deadlines and completion history.
- **Journal with sentiment analysis:** write freely and get AI insights on your emotional patterns.
- **Mood and energy check-ins:** quick daily check-ins that feed the planner.
- **Pomodoro focus sessions:** a built-in timer with break reminders.
- **Analytics:** charts of productivity and how mood links to it (FL Chart).
- **Accounts and sync:** Firebase Auth, Firestore and Storage keep everything in sync across devices.

## 🛠️ Tech stack

| Layer | Tools |
|---|---|
| App | Flutter, Dart, Provider |
| Backend | Firebase Auth, Cloud Firestore, Firebase Storage |
| AI | LLM via OpenRouter (OpenAI-compatible API) |
| Charts and alerts | FL Chart, Awesome Notifications |
| Testing | flutter_test, fake_cloud_firestore, firebase_auth_mocks |

## 🏗️ How it works

```
You ──▶ Flutter app ──▶ Firebase (Auth · Firestore · Storage)
             │
             └──▶ LLM API ──▶ subtasks · priorities · journal insights
```

1. You add tasks, journal entries and mood check-ins.
2. The app sends only what each feature needs to the LLM.
3. Results (subtasks, a new task order, insights) are saved in Firestore and shown in the app.

## 🚀 Run it locally

1. Install [Flutter](https://docs.flutter.dev/get-started/install) (Dart 3.2 or newer).
2. Clone the repo and fetch packages:
   ```bash
   git clone https://github.com/iinoufshahii/the_adaptive_planner.git
   cd the_adaptive_planner
   flutter pub get
   ```
3. Connect your own Firebase project with `flutterfire configure`.
4. Optional: for AI answers, get an API key from [OpenRouter](https://openrouter.ai/) and pass it in at run time, never in code. Without one, journal feedback and steps are made on the device:
   ```bash
   flutter run --dart-define=OPENROUTER_API_KEY=your-key-here
   ```

## 🧪 Tests

Unit, widget and integration tests live in `test/`. Run them with:

```bash
flutter test
```

The database and storage rules have their own check, which needs the [Firebase CLI](https://firebase.google.com/docs/cli) and Node.js:

```bash
firebase emulators:start --only auth,firestore,storage --project demo-adaptive-planner
node test/rules/rules_test.mjs
```

Results and the test plan are in [TEST_REPORT.md](TEST_REPORT.md). The full product write-up is in [PRODUCT_DESCRIPTION.md](PRODUCT_DESCRIPTION.md).

## 📂 Project layout

| Path | What's inside |
|---|---|
| `lib/screens/` | Dashboard, tasks, journal, Pomodoro, analytics, settings |
| `lib/Service/` | AI, task, mood, journal, focus and notification services |
| `lib/models/`, `lib/providers/` | Data models and state |
| `test/` | Unit, widget and integration tests |

## 👩‍💻 Author

**Nouf Shah** · [Portfolio](https://iinoufshahii.github.io/) · [LinkedIn](https://linkedin.com/in/noufshah)
