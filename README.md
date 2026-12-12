# Bousla (بوصلة)

An AI-powered educational intelligence platform for Educathon 2026 (Hebron University), where it placed 3rd.

Passing a course doesn't show *which* concept a student is missing, or whether the real cause is an earlier concept. Bousla helps instructors see understanding, not just grades: they run a short session, students answer from their phones in Arabic or English, and both sides get feedback built from the concepts each question tests.

Bousla is a competition prototype built by a student team. It is not a production product.

<p>
  <img src="docs/student-mobile/pixel-7-en-join.png" width="220" alt="Student joins a session on a phone, English" />
  <img src="docs/student-mobile/pixel-7-en-answer.png" width="220" alt="Student answers a question, English" />
  <img src="docs/student-mobile/pixel-7-ar-answer.png" width="220" alt="Student answers a question, Arabic" />
</p>

- **Instructor application** (Flutter): create sessions, share a link/QR code, see aggregate classroom insights.
- **Student web portal** (Flutter web): join by link or QR, answer in Arabic or English, get personal feedback and recommendations.
- **Shared backend** (Firebase) and **shared educational engine** (pure Dart).

**Tech:** Flutter, Dart, Firebase (Authentication, Firestore, Hosting, App Check, AI Logic with Gemini), ESCO skills data. Developed with Claude Code as a coding assistant.

## Team

[TEAM: add each member's name and area, as they'd like to be credited]

- **Maysam Baradiya**: backend, security, integration and deployment lead. Firebase setup and security rules, student profiles and Google sign-in, career-path data (ESCO and local job ads), AI fallbacks, pull-request reviews and deployments.

## Status (26 Nov 2026, checks updated 28 Nov)

- Live at https://bousla-educathon.web.app (Firebase Spark: Auth, Firestore, Hosting, AI Logic with App Check). Web only; students use the browser on their phones.
- Instructor: review AI-drafted questions (approve / edit / reject, no "approve all"), learning resources (AI describes, the instructor adds the link), create a session with code, link and QR, live class insights (aggregated, hidden under 3 students), close and release feedback, share the feedback link.
- Student: join by code or QR, answer in Arabic or English, personal feedback with next steps and an AI explanation (with a template fallback), knowledge map, optional personal profile by consent (Google sign-in).
- Instructor rehearsal (26 Nov): 3 participant records, 49 answers, 6 of 10 concepts displayed and 4 suppressed. Presentation mode was observed on a computer; session closure/history/rename were reported complete by the tester.
- Targeted local Flutter tests: **10/10 passed** (3 prerequisite rehearsal tests, 4 mocked teaching-strategy tests, 3 presentation-layout tests). The live prerequisite signal, live Gemini teaching tactic, and physical projector remain to be verified. The results are not evidence of real learning gains.
- Checks (cloud environment, 28 Nov, main branch): rules 57/57 (`firebase/`), engine 134/134 (`src/engine`), app 358/358, `flutter analyze` and `dart analyze` clean, `flutter build web` compiles (`src/app`). Details: `docs/implementation-plan.md`.
- Gemini explanation evaluation: one real run on 20 synthetic profiles, 20 of 20 passed the five guards (26 Nov; `src/engine/gemini_eval_report/`).
- Career path (preview, from "My profile"): a chosen job's ESCO skills compared with the student's saved evidence, plus an early sample of local job adverts (shown from 10 adverts). "Add a course from outside Bousla" is an interface preview only (nothing uploaded or saved). Data: `src/app/assets/careers/`, `data/careers/`.
- Not done yet: outline topic extraction and the AI self-check for outside courses, a cross-checked local-adverts sample, longitudinal analytics. Details and limits: `docs/implementation-plan.md`, `docs/ethics-privacy.md`.
- Commands (build, deploy, run, seed, tests): `.\bousla help` on Windows, `./scripts/bousla.sh help` elsewhere; see `firebase/README.md`. Without Firebase settings the app runs in an offline demo mode (in-memory data) and shows a "LOCAL DEMO" corner banner.

## Running the checks

```bash
# Data validation (Python 3.9+, no packages needed)
python src/ai/validate_data.py data/courses/database-systems
python -m unittest discover -s src/ai/tests

# Engine (Dart 3.5+ or Flutter's bundled Dart)
cd src/engine
dart pub get
dart test
```

## Documentation

- `docs/project-context.md` — product vision and requirements.
- `docs/architecture.md` — target technical design.
- `docs/implementation-plan.md` — phased plan to the competition.
- `docs/ethics-privacy.md` — privacy principles, what is implemented, known limits.
- `docs/demo-script.md` — demo flow and rehearsal status.
- [Instructor QA and rehearsal log](docs/qa/Bousla_QA_2026-11-26.md) — observed results, targeted tests and outstanding live checks.
- `docs/surveys/survey-design.md` — survey overview.
- `CLAUDE.md` — working instructions for Claude Code, the AI coding assistant used in development.
