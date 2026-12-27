# JemawLift on Google Play

Everything to paste or upload in [Play Console](https://play.google.com/console), in order.
The form answers describe the app as of 27 December 2026. Check them yourself before you submit: you are
the one declaring them.

## 1. Create the app

| Field | Value |
|---|---|
| App name | `JemawLift: Form Check & Coach` |
| Default language | English (United States) |
| App or game | App |
| Free or paid | Free (can't be changed to paid later) |
| Package name, if asked | `com.lemidb.jemawlift` |

## 2. Store listing

| Field | File |
|---|---|
| Short description | [short_description.txt](short_description.txt) |
| Full description | [full_description.txt](full_description.txt) |
| App icon | [play_store_icon.png](../fitness_ai_ui/assets/icon/play_store_icon.png) |
| Feature graphic | [feature_graphic.png](feature_graphic.png) |
| Phone screenshots | the 5 files in [screenshots](screenshots) |

Category: **Health & Fitness**. Contact email: `lemimelkamu@gmail.com`, the same as `support_email` in the backend and `supportEmail` in the app.

## 3. App content forms

| Form | Answer |
|---|---|
| Privacy policy | `https://fitness-progress-tracker-atyq.onrender.com/privacy` |
| App access | Some functionality is restricted. Give reviewers a test account you made for them (email and password) |
| Ads | No ads |
| Advertising ID | Not used |
| Target audience | 18 and over only |
| Content rating | Category: all other app types. No violence, sex, drugs, gambling, or user-to-user sharing |
| Health apps | Activity and fitness. Not a medical device |
| Government, financial, news | No |

## 4. Data safety

- Does the app collect or share required data types? **Yes**
- Encrypted in transit? **Yes**
- Account creation: **username and password**, and **OAuth**
- Account deletion link: `https://fitness-progress-tracker-atyq.onrender.com/delete-account`
- Can users ask to delete some data without deleting the account? **Yes**, with the same link

Collected data. For every row: **Collected, not shared** (Supabase, Render and Google Gemini process it for us
as service providers) and **not** processed ephemerally.

| Data type | Required? | Purpose |
|---|---|---|
| Name (username) | Optional | Account management, app functionality |
| Email address | Required | Account management |
| User IDs | Required | Account management, app functionality |
| Other info (age, biological sex) | Optional | App functionality, personalization |
| Health info (injury notes, body weight, height, sleep) | Optional | App functionality, personalization |
| Fitness info (workouts, goals) | Optional | App functionality, personalization |
| Videos (Form Check clips) | Optional | App functionality |
| Other user-generated content (notes, planned sessions) | Optional | App functionality |

Leave everything else unticked: no location, contacts, financial data, messages, or advertising IDs.

## 5. Closed testing, then production

1. **Testing → Closed testing → Create track.** Accept Play App Signing and let Google create the app signing key.
2. Upload the `.aab`. Release notes: `First release of JemawLift.`
3. Add at least 12 testers by email (15 or more is safer), then send for review.
4. Send testers the opt-in link. At least 12 must stay opted in for 14 days in a row.
5. **Dashboard → Apply for production**, then create the production release.

The 12-tester rule applies to personal accounts created after 13 November 2023.

## Before the public launch

- **Gemini billing:** link a billing account to the Gemini API project. Without it, Google may use clips to
  improve its products and have people review them, and the app may not be offered in the EEA, the UK or Switzerland
  ([terms](https://ai.google.dev/gemini-api/terms)). Set a spending limit too.
- **Google sign-in:** in Google Cloud, change the name on the OAuth consent screen to JemawLift and publish it if it is still in "Testing".
- **Supabase emails:** change the product name in the email templates, if they mention the old one.

## Building the next version

Raise the number after `+` in `version:` in `fitness_ai_ui/pubspec.yaml` (each upload needs a higher one), then
run `flutter build appbundle --release` in `fitness_ai_ui/`. The file is `build/app/outputs/bundle/release/app-release.aab`.
Screenshots: `powershell -File tool/store_screenshots.ps1`.
