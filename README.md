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

## ✅ Completed Screens

### Phase 0 — Setup
- `app_theme.dart` — colors, text styles
- `app_router.dart` — named routes
- `main.dart` — entry point

### Phase 1 — Onboarding & Auth
- Splash screen (FTUE) with auto-advance
- Role selection (Child / Parent / Teacher / Admin)
- Login & Signup (AuthenticationHub)
- SSO Name Collection
- Secure Parent screen + PIN setup
- Parent Onboarding
- Child Profile Setup
- Teacher Onboarding
- Returning User Flow

### Phase 2 — Child Role
- Child Dashboard (with tabs)
- Learn, Map, Rewards, Profile tabs
- Activities Library
- Learning Module
- Full Learning Map
- Activity Player (with steps, quit confirm, celebration screen)

### Phase 6 — Assessment
- Assessment Hub
- Assessment Module
- Letter & Word Fun
- Quick Naming
- Sound Games
- Writing Quest
- Assessment Complete

---

## ⏳ In Progress

- Phase 3 — Parent screens
- Phase 4 — Teacher screens
- Phase 5 — Admin screens
- Phase 7 — Assistive Tools
- Phase 8 — Shared Widgets (AI chat, notifications, settings)

---

## 🎨 Theme & Colors

| Name | Hex |
|---|---|
| Primary | `#030213` |
| Background | `#FFFFFF` |
| Destructive | `#D4183D` |
| Muted | `#ECECF0` |
| Muted Text | `#717182` |
| Input Background | `#F3F3F5` |
| Parent Accent | `#10B981` |
| Teacher Accent | `#F59E0B` |
| Admin Accent | `#3B82F6` |

---

## 👥 User Roles

| Role | Dashboard |
|---|---|
| Child | ChildDashboard |
| Parent | ParentDashboard |
| Teacher | TeacherDashboard |
| Admin | AdminDashboard |

---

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
