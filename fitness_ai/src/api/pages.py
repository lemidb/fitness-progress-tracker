"""Public web pages Google Play requires: the privacy policy and account deletion.

Keep them true. If the app starts to collect, share or keep something new, change
the text and `UPDATED` here, and the Data safety form in Play Console.
"""
from __future__ import annotations

from html import escape

from fastapi import APIRouter
from fastapi.responses import HTMLResponse

from src.core.config import get_settings

router = APIRouter(include_in_schema=False)

APP_NAME = "JemawLift"
UPDATED = "27 December 2026"

_HEADERS = {
    "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
    "X-Content-Type-Options": "nosniff",
    "Referrer-Policy": "no-referrer",
}

_LAYOUT = """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title} – {app}</title>
<style>
:root {{ color-scheme: light dark; }}
body {{ font: 17px/1.6 system-ui, sans-serif; max-width: 42rem; margin: 0 auto; padding: 2rem 1.25rem 4rem; }}
h1 {{ line-height: 1.2; margin-bottom: .25rem; }}
h2 {{ margin-top: 2rem; font-size: 1.25rem; }}
li {{ margin: .4rem 0; }}
</style>
</head>
<body>
<h1>{title}</h1>
<p>{app} · Last updated {updated}</p>
{body}
</body>
</html>"""

_PRIVACY = """
<p>{app} is a workout tracker. This page explains what the app collects, why, who
processes it, and how to remove it.</p>

<h2>What we collect</h2>
<ul>
<li><strong>Account:</strong> your email address and username. If you sign in with Google, we also
receive your name and profile picture address from Google. We never see your Google password, and
{app} passwords are stored only in protected (hashed) form.</li>
<li><strong>Training profile, if you fill it in:</strong> goal, age, biological sex, height, body
weight, experience, schedule, equipment, preferences, and any injury or limitation notes you write.</li>
<li><strong>Workouts and calendar:</strong> exercises, sets, weights, repetitions, effort, mood, energy and sleep ratings,
notes, and the sessions you plan.</li>
<li><strong>Form Check videos:</strong> only a video you choose yourself, or a public YouTube link you
paste.</li>
<li><strong>Technical records:</strong> our servers log requests, internal account IDs, IP addresses and errors to
keep the service working and secure.</li>
</ul>
<p>The app has no ads and no advertising or analytics trackers, and it does not read your location,
contacts or health apps.</p>

<h2>How we use it</h2>
<p>We use it to run your account, save and show your training, calculate progress and suggestions,
check your form when you ask, and keep the service secure. We do not sell your data or use it for
advertising.</p>

<h2>Form Check and AI</h2>
<p>When you start a Form Check, your video (or the YouTube link) and the exercise name are sent through our
server to Google's Gemini service, which returns the feedback. Your name, email and training profile are not sent
with it. Our server does not save the video. We ask Google to delete an uploaded video as soon as the check
ends; if that request fails, Google deletes it automatically within about 48 hours. The result is kept in
memory for a short time and is not added to your account. Google handles the request under the
<a href="https://ai.google.dev/gemini-api/terms">Gemini API terms</a>. Don't upload videos
of other people without their permission.</p>

<h2>Who processes your data</h2>
<ul>
<li><strong>Supabase</strong> stores accounts and training data.</li>
<li><strong>Render</strong> hosts our server.</li>
<li><strong>Google</strong> provides Gemini for Form Check, Google sign-in if you choose it, and the
YouTube player when you use a YouTube link.</li>
</ul>
<p>These companies may process data in countries other than yours. We share data with
nobody else, unless the law requires it.</p>

<h2>Security</h2>
<p>Data travels over encrypted connections (HTTPS), and each account can only reach its own data. No
system is perfectly secure, so please use a strong, unique password.</p>

<h2>How long we keep it, and your choices</h2>
<p>We keep account and training data until you delete it. In the app you can edit your profile, delete
workouts, and export your history. You can also <a href="/delete-account">delete your account</a> and its data
at any time. Server logs, and any backups our hosting companies make, expire on those companies' schedules. You can also
contact us to ask for a copy, a correction or deletion of your data.</p>

<h2>Age</h2>
<p>{app} is for adults aged 18 and over. We do not knowingly collect data from anyone younger; contact
us if you think we have, and we will delete it.</p>

<h2>Not medical advice</h2>
<p>{app} is not a medical device and does not diagnose, treat, cure or prevent any medical condition.
Talk to a healthcare professional before you start or change an exercise programme.</p>

<h2>Changes and contact</h2>
<p>If this policy changes, we will update this page and its date. Questions or requests: {contact}.</p>
"""

_DELETE = """
<p>You can permanently delete your {app} account and its data in the app, or ask us to do it.</p>

<h2>In the app</h2>
<ol>
<li>Open {app} and sign in.</li>
<li>Go to <strong>Profile</strong> and tap <strong>Delete account</strong>.</li>
<li>Tick the box to confirm, then tap <strong>Delete permanently</strong>.</li>
</ol>
<p>You can export your workouts first from the same screen.</p>

<h2>Without the app</h2>
<p>Contact us at {contact}, from the email address of your account, with the subject “Delete my
{app} account”. We may ask you to confirm that the account is yours, and will delete it within 30
days.</p>

<h2>What is deleted</h2>
<p>Your sign-in account, email address, username, training profile, workouts, calendar and custom
exercises. This cannot be undone.</p>

<h2>What is kept</h2>
<p>Nothing in your account. Server logs, which can hold an internal account ID, and any backups our hosting
companies make, expire on those companies' schedules.</p>

<h2>Delete only some data</h2>
<p>To keep your account, you can delete single workouts under <strong>History</strong> and clear
profile details under <strong>Profile</strong>, or contact us.</p>

<p><a href="/privacy">Privacy policy</a></p>
"""


def _page(title: str, body: str) -> HTMLResponse:
    email = escape(get_settings().support_email.strip())
    contact = (
        f'<a href="mailto:{email}">{email}</a>'
        if email
        else f"the developer contact on {APP_NAME}'s Google Play page"
    )
    return HTMLResponse(
        _LAYOUT.format(
            title=title, app=APP_NAME, updated=UPDATED, body=body.format(app=APP_NAME, contact=contact)
        ),
        headers=_HEADERS,
    )


@router.api_route("/privacy", methods=["GET", "HEAD"])
async def privacy_policy() -> HTMLResponse:
    return _page("Privacy policy", _PRIVACY)


@router.api_route("/delete-account", methods=["GET", "HEAD"])
async def delete_account_page() -> HTMLResponse:
    return _page("Delete your account", _DELETE)
