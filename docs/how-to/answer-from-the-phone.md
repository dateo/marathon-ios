---
type: Howto
title: "How do I answer from the phone?"
description: "Answer decisions, dictate messages on the phone, questions, finished turns, ask_user questions, interrupted sessions and startup questions in the Inbox tab, with a swipe, or from the notification with Allow, Deny, Reply, Yes and No, or a numbered option."
tags: [howto, inbox, a2ui, notifications, answer]
aliases: [inbox, permission, allow, deny, reply, open points]
status: stable
timestamp: "2026-12-03T17:00:00Z"
generated: {by: docs-agent/1, at: "2026-12-03T17:00:00Z"}
sources:
  - Sources/Marathon/Features/Chat/Dictation.swift
  - Sources/Marathon/Features/Inbox/InboxView.swift
  - Sources/Marathon/A2UI/A2UISurface.swift
  - Sources/Marathon/A2UI/A2UISurfaceView.swift
  - Sources/Marathon/Core/Inbox.swift
  - Sources/Marathon/Push/AppDelegate.swift
  - Sources/Marathon/Push/PushManager.swift
  - Sources/Marathon/Features/Chat/ChatView.swift
  - Sources/Marathon/App/AppModel.swift
  - Sources/Marathon/Core/Models.swift
---

# How do I answer from the phone?

Open the **Inbox** tab, tap a request and use its buttons; or answer a decision or a finished
turn straight from its notification. The stack takes the first answer, whether it came from the
app, the web UI or the terminal.

# What is in the inbox?

The **Inbox** tab lists every request the agents wait for, newest first, in two groups:
**Needs you** (everything that waits for an answer) and **Finished turns** (turns that ended
without open points). Each row shows the agent in its colour, the kind as a badge, the age, the
summary and the folder the session works in.

| Badge | Kind | Answer |
|---|---|---|
| **Decision** | An agent asks to run a tool (`permission`) | Allow, or Deny with a reason |
| **Question** | A question with options, or an `ask_user` question from the stack's MCP server | Pick the options or type the answer |
| **1 open point**, **N open points** | A finished turn with a `Still open:` list | One answer per point, then Reply |
| **Idle** | A finished turn | Reply with the next prompt, or dismiss |
| **Background** | A finished turn while background commands still run | Nothing; the agent goes on by itself |
| **Interrupted** | A resumed session whose background work was stopped | Continue the task, or dismiss |
| **Startup question** | A question before a session starts, such as trusting a folder | Choose an option |
| **Urgent** | Added to an `ask_user` question marked urgent | |

**Sending…** means the stack is delivering your answer to the agent; **Not delivered** means it
could not, and the request says why.

# How do I answer a request?

1. Tap the request. Its header shows the agent, the kind, the working folder and, if a delivery
   failed, why.
2. Below it is the request's form, the same one the web UI shows: text, choices (as chips, or as a
   list with radio buttons or, under "Select all that apply", check boxes) and text fields.
3. The answer buttons sit at the bottom of the screen, the primary one first. **Deny** is shown
   as a danger button.
4. Tap the button. The request closes when the stack has taken the answer; if it did not, a
   "Not sent." banner says why and the form keeps what you typed.

If the request was answered elsewhere while you looked at it, the screen says **Answered**.
The speech-bubble button at the top opens the session's conversation.

# How do I answer with a swipe?

Swipe a row to the left:

- a **Decision**: **Allow** or **Deny**;
- a finished turn or an **Interrupted** session: **Dismiss**.

# How do I answer from a notification?

Long-press the notification (or pull it down) to see its actions:

- a decision has **Allow** and **Deny**;
- a finished turn has **Reply**: type the next prompt and tap **Send**;
- a question with a few options has one button per option: **Yes** and **No**, or **1** to
  **4** with the options numbered in the notification's text. This covers a finished turn with
  exactly one open point that has options (plus **Reply**), the agent's question with one
  single-choice question, an `ask_user` yes/no or choice, and a startup question.

A question with several open points, more options or a free answer has no answer buttons:
tap it to answer in the app.

iOS asks for Face ID or the passcode before it runs the action, also when the phone is
unlocked. Any other notification opens the request when you tap it. When an answer cannot be
sent, a new notification "Answer not sent" says why; tap it to open the request.

# How do I start a new session?

The **+** at the top of the **Inbox** or **Agents** tab opens **New session**: the stack's form with
the agent, an optional folder and first prompt, and, where the stack offers them, an earlier
session to continue. It is sent like any answer.

# How do I dictate a message?

In a conversation, tap the microphone beside the message box and speak; the words appear in the
box as you speak. Tap the square to stop (a dictation stops by itself after a minute). Read and
correct the text, then send it as usual. Sending while you dictate ends the dictation.

Dictation runs on the iPhone only: Apple's speech recognition with its on-device model, in the
language of the phone (English where the phone's language has none). The audio is not sent to
your stack, to Apple or anywhere else, and it costs your stack nothing. The first time, iOS asks
for the microphone and for speech recognition.

The app uses the first on-device model it finds: the phone's language and region, the same
language in another region (English, US for English, UK), then the phone's other languages.
Where this iPhone has no on-device model for any of them, the app says so and does not dictate;
the keyboard's own microphone still works then.

The stack's admin can take the microphone out of the app: `SPEECH_TO_TEXT_APP=off` in the stack's
`.env` (the web UI's Settings page, **Speech to text**), then apply. The app asks the stack
(`GET /api/transcribe`, its `app` field) when a conversation opens; a stack too old to say leaves
the microphone in. This switch is separate from the web UI's microphone (`SPEECH_TO_TEXT`).

# How do I find the request of a conversation?

When a session waits in the inbox, its conversation shows the request as a strip at the top;
tap it to answer.

# What if an answer is not delivered?

| What you see | What it means | What to do |
|---|---|---|
| **Not delivered** with "… is no longer running in pane …" | The session the request belongs to has ended | Resume the session (Sessions tab) and answer again, or answer in the terminal |
| "Not sent." with "Your sign-in is no longer valid" | The token or SSO session ended | Sign in again; nothing you sent was lost |
| "No dictation." with "… is off for marathon" | Microphone or speech recognition was not allowed | Allow both in Settings › marathon |
| "No dictation." with "This iPhone has no on-device speech model for …" | No on-device model for the phone's language, nor for the same language in another region or the phone's other languages | Turn on Dictation in Settings › General › Keyboard and add the language under Dictation Languages, so the iPhone downloads its model; meanwhile use the keyboard's microphone |
| "The stack does not answer." at the top of the inbox | The phone lost the stack (VPN off, broker restarting) | The app tries again every few seconds |

# Limitations

- The app shows the forms the stack sends; a kind of request the stack adds later appears with
  its kind as the badge until the app learns its word.

# Citations

1. `Sources/Marathon/Features/Inbox/InboxView.swift`: the list, the groups, swipes, the request screen.
2. `Sources/Marathon/Core/Inbox.swift`: the kinds and their badges, `needsYou`.
3. `Sources/Marathon/A2UI/A2UISurface.swift`, `A2UISurfaceView.swift`: the form and the action bar.
4. `Sources/Marathon/Push/AppDelegate.swift`, `PushManager.swift`: notification actions.
5. `Sources/Marathon/Features/Chat/ChatView.swift`: the waiting strip in a conversation and the microphone.
6. marathon `broker/a2ui.go`: the New session form.
7. `Sources/Marathon/Features/Chat/Dictation.swift`: dictation on the phone (`requiresOnDeviceRecognition`).
8. `Sources/Marathon/Core/Models.swift`: `SpeechInfo`, the stack's `app` switch for the microphone.
