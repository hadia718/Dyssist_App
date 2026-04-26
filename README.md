# Dyssist — Dyslexia Learning App 🧠📱

A Flutter/Dart mobile app for Android, converted from a React/TypeScript Figma design.

---

## 🚀 Getting Started (For New Developers)

### 1. Prerequisites
Make sure you have these installed on your computer:
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (version 3.0 or above)
- [Android Studio](https://developer.android.com/studio)
- [Git](https://git-scm.com/downloads)

### 2. Clone the Repository
Open your terminal and run:
```
git clone https://github.com/hadia718/Dyssist_App.git
```

### 3. Open the Project
- Open **Android Studio**
- Click **Open**
- Select the `Dyssist_App` folder you just cloned

### 4. Install Dependencies
In the Android Studio terminal at the bottom, run:
```
flutter pub get
```

### 5. Run the App
Connect an Android device or start an emulator, then run:
```
flutter run
```

---

## 📁 Project Structure

```
lib/
├── main.dart                  # App entry point
├── app_router.dart            # All named routes / navigation
├── theme/
│   └── app_theme.dart         # Colors, text styles, border radius
├── screens/
│   ├── onboarding/            # Splash, role select, PIN, signup flows
│   ├── auth/                  # Login & authentication screens
│   ├── child/                 # Child dashboard, activities, learning map
│   ├── parent/                # Parent dashboard & progress (in progress)
│   ├── teacher/               # Teacher dashboard & tools (in progress)
│   ├── admin/                 # Admin dashboard (in progress)
│   ├── assessment/            # All 7 assessment screens
│   └── tools/                 # Assistive tools (in progress)
└── widgets/                   # Reusable shared widgets
```

---

## ✅ Dyssist Flutter App — Handoff Summary

### What's Done

**Phase 0 — Setup** ✅
- `main.dart`, `app_router.dart`, `app_theme.dart`

**Phase 1 — Onboarding & Auth** ✅
- `ftue_screen.dart`, `master_entry_screen.dart`, `auth_screen.dart`, `login_page.dart`, `sso_name_screen.dart`, `secure_parent_screen.dart`, `set_pin_screen.dart`, `parent_onboarding_screen.dart`, `child_profile_setup_screen.dart`, `teacher_onboarding_screen.dart`, `returning_user_screen.dart`

**Phase 2 — Child Role** ✅ (Fully working)
- `child_dashboard_screen.dart` — all 4 tabs wired up
- `child_side_nav.dart`, `ai_helper_chat.dart`, `success_modal.dart`, `learning_path_preview.dart`
- `learn_tab.dart` — fixed, uses `onSelectActivity` callback
- `map_tab.dart` — fixed, `TickerProviderStateMixin`, correct `Activity` constructor, correct `arguments` map
- `rewards_tab.dart` — clean, no changes
- `profile_tab.dart` — wired with `level`, `points`, `streak`
- `activity_player_screen.dart` — working, `_handleReturnToPath` fixed
- `child_activities_screen.dart` — exists, uses own `ActivityItem` class
- `learning_module_screen.dart`, `full_learning_map_screen.dart` — exist as stubs

---

### Key Fixes Made
1. `learn_tab.dart` — removed `ActivityPlayerOverlay` dependency
2. `map_tab.dart` — fixed `TickerProviderStateMixin`, `Activity` constructor, missing `'activity':` key in arguments
3. `app_router.dart` — fixed `activityPlayer` route to convert `Activity` → `ActivityData`, added `Navigator.canPop` check in `onClose`
4. `activity_player_screen.dart` — removed double navigation in `_handleReturnToPath`
5. `child_dashboard_screen.dart` — replaced all 4 stub methods with real widgets

---

### Critical Facts for Next Claude

- `Activity` constructor (from `learn_tab.dart`) requires: `id`, `title`, `category`, `emoji`, `duration`, `points`, `difficulty` (enum), `isLocked`, `color` — all required
- `ActivityData` constructor (from `activity_player_screen.dart`) requires: `id`, `title`, `emoji`, `points` — only 4 fields
- Router converts `Activity` → `ActivityData` using `dynamic` cast
- `ProfileTabView` requires: `level`, `points`, `streak`
- `RewardsTabView` takes no parameters
- `MapTabView` takes optional `onBack`, `onOpenAI`
- `LearnTabView` requires `onSelectActivity`, optional `onBack`, `onOpenAI`, `initialCategory`
- App name: **Dyssist**, child avatar: 🦕, username: **Alex**
- Parent PIN hardcoded: `1234`
- Default values: `_level = 5`, `_points = 1250`, `_streak = 5`
- `activityPlayer` route navigates back to `childDashboard` and clears stack on complete

---

### Still To Do
- **Phase 2 remaining:** `child_activities_screen.dart` (needs `ActivityItem` → `Activity` fix), `learning_module_screen.dart`, `full_learning_map_screen.dart`
- **Phase 3:** Parent role screens
- **Phase 4:** Teacher role screens
- **Phase 5:** Admin role screens
- **Phase 6:** Assessment screens (partially done — hub + 4 quest screens exist)
- **Phase 7:** Assistive Tools screens
- **Phase 8:** Shared widgets (`ai_assistant_popup`, `notification_screen`, `profile_screen`, `settings_screen`, etc.)

---

### Push to GitHub
Run these 3 commands in your terminal:

```bash
git add .
git commit -m "wire up all 4 tabs and fix navigation in child dashboard"
git push
```



## 🔑 Key Technical Notes (For Backend Developer)

- Navigation uses **named routes** defined in `app_router.dart`
- All colors and styles come from `lib/theme/app_theme.dart` — do not hardcode hex values
- Callbacks between screens use `VoidCallback` or typed function parameters
- State management is currently `setState()` — ready for backend integration with a state management solution (Provider / Riverpod recommended)
- Assets (fonts, images) are declared in `pubspec.yaml`
- The app name is **Dyssist**

---

## 🤝 Contributing

1. Make sure you are added as a collaborator on this repository
2. Clone the repo (see Getting Started above)
3. Create a new branch for your work:
```
git checkout -b your-feature-name
```
4. Make your changes, then push:
```
git add .
git commit -m "Description of what you did"
git push origin your-feature-name
```
5. Open a Pull Request on GitHub

---

## 📬 Contact
For questions about the project structure or screen conversions, reach out to the project owner via GitHub.
