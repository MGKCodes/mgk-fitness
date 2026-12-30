import '../../../core/brand.dart';
import 'legal_document.dart';

/// The in-app legal copy. **Mirrors `docs/`** — see [LegalDocument] for the
/// drift rule. Change the doc and this file together, in one commit.

/// `docs/medical-disclaimer.md`. Runio prescribes physical load, so this is
/// surfaced at onboarding *before anything is generated* (the gate in
/// `CoachFlow`) and stays reachable from the legal screen.
const LegalDocument medicalDisclaimer = LegalDocument(
  title: 'Medical disclaimer',
  lead:
      '$kProductName provides general fitness and training information and '
      'generates running training plans. It is not medical advice and is '
      'not a substitute for professional medical care.',
  sections: <LegalSection>[
    LegalSection(
      bullets: <String>[
        'Consult a physician before starting any training programme, '
            'especially if you have a heart condition, injury, are pregnant, '
            'or have any medical concern.',
        'Stop and seek medical attention if you experience chest pain, '
            'dizziness, shortness of breath, or any unusual pain during or '
            'after exercise.',
        'Training plans are generated from the information you provide and '
            'general principles. They cannot account for your full medical '
            'history and may not be appropriate for you.',
        'Metrics such as calories and effort are estimates, not measurements.',
        'Heart rate comes from what you wear and can be wrong. The app shows '
            'it and does not watch it for signs of a problem.',
        'You are responsible for training within your own limits and for your '
            'own safety.',
      ],
    ),
  ],
  footnote:
      'By using the app you acknowledge that you exercise at your own risk '
      'and that MGKCodes Ltd is not liable for injury or health issues '
      'arising from use of the app.',
);

/// `docs/privacy-policy.md`. Reachable from the legal screen, and required to be
/// linked in-app before submission (`docs/compliance.md`).
const LegalDocument privacyPolicy = LegalDocument(
  title: 'Privacy policy',
  lead:
      '$kProductName is a running coach. Your runs and plans live on your '
      'phone; backing them up to our servers is optional and off until you '
      'ask. If you agree, the coach sends your training, and what you say in '
      'the conversation, to an AI provider, and it sends some of that without '
      'you asking it anything. Heart rate and calories measured during a run '
      'stay on your phone and in Apple Health: we never receive them. We do '
      'not sell your data. You can delete everything at any time.',
  sections: <LegalSection>[
    LegalSection(
      heading: 'What we collect',
      bullets: <String>[
        'Account data — your email address, the account identifier it is '
            'keyed to, the name you choose to give, if you give one, and the '
            'date you gave the coach permission to send your training to the '
            'AI provider, if you did. Only if you create an account; the app '
            'works without one. If you sign in with Apple or Google, we ask '
            'them for an email address and an identifier. Google may send '
            'your name and a link to your profile picture anyway; they are '
            'kept with your login, and when the coach first asks what to call '
            'you, your first name from Google is offered as a suggestion you '
            'can keep, change or clear. Nothing asks for a name after Sign in '
            'with Apple. With Apple’s Hide My Email, the address is one Apple '
            'forwards to yours, and we never see the real one. The name is '
            'your MGKFitness account’s, so Lift shows the same one: it is '
            'optional, you can change or remove it at any time, and it is '
            'never sent to the AI provider.',
        'A profile photo, if you choose one — and it is the one thing here '
            'we never receive. It is copied into the app’s own storage, and it '
            'is never uploaded to us or sent to your coach. Your phone’s own '
            'backup (iCloud or Google) may include it, as it may include the '
            'rest of the app’s data; that backup is between you and Apple or '
            'Google. Remove it in Account, or by deleting the app.',
        'Profile data — your unit preference, and your running profile: '
            'current volume, longest run, available days, a recent race or '
            'time trial, and any injury notes you choose to give. We do not '
            'ask for your date of birth or your weight.',
        'Activity data — the runs you record, and any you add by hand: '
            'route points, distance, duration, pace, splits, how hard you '
            'said the run felt, and any note you write on a run. If you say a '
            'run was a race, its distance, and its name and official time if '
            'you give them. If you give Apple Health permission we also read '
            'your step count for the run. A heart rate you type in yourself '
            'is kept with the run like the rest of it.',
        'Heart rate and active energy, on an iPhone with iOS 26 or later, '
            'if you allow it in Apple Health. Run reads both while you run '
            'and keeps the average and highest heart rate, the average for '
            'each split and the total energy with that run. Heart rate needs '
            'something you wear that measures it and passes it to Health, '
            'such as AirPods Pro 3. We never receive these figures. They are '
            'kept on your phone, they are not part of the backup, so they do '
            'not follow you to a new phone, and they are not sent to the '
            'coach.',
        'Training data — generated plans and sessions, with the steps and '
            'paces of each session, whether it was marked done or skipped, '
            'and the plans you have finished with or stopped early, so your '
            'coach knows what you have already tried.',
        'What you say to your coach — your messages, the coach’s replies, '
            'and a short rolling summary of what matters across conversations. '
            'This is free text you wrote, so it may contain anything you chose '
            'to tell it, including how you feel and where you hurt. Treat it as '
            'the most personal thing here, because it is.',
        'What the coach writes on your screens: a review of a finished '
            'run, a line on Today, a line on Plan, and a check-in when a week '
            'ends. They are kept on your phone only and are not part of the '
            'backup.',
        'Reports — if you report one of the coach’s replies, or something '
            'it wrote on a screen: the words you reported, the reason you '
            'chose and any note you add, kept with your account so we can '
            'review it. They are deleted with your account.',
        'Usage records — for each AI request, when it was made, which '
            'part of the coach it came from, how many tokens it used and what '
            'it cost. Needed to enforce fair-use limits and keep the service '
            'affordable; it holds no training or message content.',
      ],
      paragraphs: <String>[
        'We collect only what the coaching product needs (data minimisation).',
      ],
    ),
    LegalSection(
      heading: 'Health data',
      paragraphs: <String>[
        'Activity, training and profile data, including how hard a run '
            'felt, are health data: special-category data under UK GDPR. We '
            'process it to provide the coaching service you request. The '
            'lawful basis is your explicit consent: the coach asks for it '
            'before anything is sent to the AI provider, backup asks for it '
            'before anything is stored on our servers, and you can withdraw '
            'either in Settings, or all of it by deleting your data.',
        'Apple HealthKit data is read, and a workout is saved to Health, '
            'only with your permission, which your iPhone asks for. What we '
            'ask for depends on your phone:',
      ],
      bullets: <String>[
        'On any iPhone, your step count over each run you record. It is '
            'stored alongside that run, so it is backed up with the run if '
            'backup is on.',
        'On iOS 26 or later, your heart rate and active energy while you '
            'run, to show them during the run and on the finished run. They '
            'stay on your phone, as described above.',
        'On iOS 26 or later, saving a workout. When you finish a run, Run '
            'asks Health to save it as a workout. The workout holds when the '
            'run started, paused and ended, and what Health itself measured '
            'during it, such as heart rate and energy. We do not add your '
            'route or the distance Run measured. Your iPhone also asks to let '
            'Run read workouts, because Apple needs that before it measures '
            'heart rate. Run does not read or import your other workouts.',
      ],
    ),
    LegalSection(
      paragraphs: <String>[
        'A workout saved to Health belongs to your Health app from then '
            'on, and other apps you let read Health can see it. Deleting a '
            'run, your account or Run itself does not remove it: delete it in '
            'the Health app. To stop Run reading or saving, use Settings › '
            'Privacy & Security › Health on your iPhone. Your runs record '
            'just the same without it.',
        'HealthKit data is never used for advertising, is not sent to the '
            'AI provider and is not shared with third parties for their own '
            'purposes.',
        'On Android the app requests no health permissions at all.',
      ],
    ),
    LegalSection(
      heading: 'Who we share it with',
      bullets: <String>[
        'Supabase — hosts our database, authentication, and server functions.',
        'OpenRouter — routes our AI requests to the model provider that '
            'serves the model we have selected. Requests are made by our '
            'server, not your device, so the provider never sees your IP '
            'address or device. What we send, and when, is in "What the coach '
            'is sent" below.',
        'RevenueCat — handles subscription purchases and tells our server '
            'whether yours is active. We send it your account identifier and '
            'nothing else: no runs, no training data, and nothing you said to '
            'your coach. Like any purchase SDK it also collects technical '
            'information of its own about the install, such as a device-scoped '
            'identifier, your store country and your app version.',
        'Esri — serves the basemap tiles behind your route while you run and, '
            'once you have allowed location, the few around where you are when '
            'you open the app, so the map is ready before you start; receives '
            'the map coordinates being displayed or loaded and, like any web '
            'request, your IP address. This happens whether or not you have an '
            'account. The tiles are kept in the app’s cache on your phone, so '
            'the map can still draw without a signal; we never receive them.',
        'SMTP2GO — sends the emails your account needs: a code and a link to '
            'confirm your address when you sign up, the link to reset your '
            'password, '
            'and a note when your password changes. It receives your email '
            'address and the email itself, through its servers in the EU, and '
            'nothing about your training. Its open and click tracking are '
            'turned off.',
      ],
      paragraphs: <String>[
        'We do not sell personal data, and we do not use it for third-party '
            'advertising. The app contains no analytics, no advertising SDK '
            'and no crash reporter, and reads no advertising identifier.',
        'Apple and Google are not sub-processors. They are two of the three '
            'ways you can sign in, beside an email address and a password, and '
            'they hold your Apple ID or Google account on their own terms. They '
            'pass us an email address and an identifier; we tell them nothing '
            'about your training. Choosing Hide My Email with Apple starts a '
            'separate account, because the address Apple gives us is not one '
            'any other account uses. On an iPhone, deleting an account made '
            'with Apple asks Apple to confirm first, so that when the login '
            'goes we can also end the app’s access to your Apple ID. With an '
            'email, the app asks for the address first and checks it against '
            'our accounts, to show the right next step: your password, the way '
            'that address already signs in, or a new account.',
      ],
    ),
    LegalSection(
      heading: 'What the coach is sent',
      paragraphs: <String>[
        'The coach asks first. Before anything is sent to OpenRouter the '
            'app asks your permission, saying what is sent and what is not, '
            'and until you agree nothing is. If you agreed before version '
            '2.0.0, it asks you again before the coach next answers, because '
            'it now sends more. What we send depends on what the coach is '
            'doing:',
      ],
      bullets: <String>[
        'To write or change a plan: your training profile and the plan '
            'itself: goals, volumes, available days, session history, a '
            'recent race or time trial, what you ask to be changed, how far '
            'you have run that week, and your injury notes if you gave any. '
            'While you have a plan, the app asks for the next week’s sessions '
            'by itself.',
        'To hold a conversation: a written summary of your training and '
            'of what you have told the coach before, up to your last twenty '
            'messages, as you wrote them, and up to four older messages of '
            'yours that the coach recalls because they match what you are '
            'asking. The summary holds your goal and your plan; this week day '
            'by day, with each session’s steps and target paces and what you '
            'ran against it; your most recent runs; the pace of each split of '
            'your last run and how hard you said it felt, out of 10; your '
            'earlier plans, finished or stopped early; and the names you give '
            'your regular runs, such as a club. If you told your coach about '
            'an injury, a symptom or how you are feeling, that text is sent.',
        'To look something up during a conversation: when that summary is '
            'not enough, the coach can ask your phone for more, and the app '
            'answers by itself. It can ask for any day or dates in your log, '
            'up to 93 days at a time; any week of your plan; and your best '
            'times, longest run and fastest pace. A run is given as its date, '
            'distance, time, pace, splits and how hard it felt, and that it '
            'was a race with its official time. One question can send '
            'training up to three times. The app shows what the coach looked '
            'at, and an answer that quotes it is kept in your conversation '
            'like any other.',
        'To write on your screens, without you asking anything: when you '
            'finish a run, or correct one it has reviewed, that run’s '
            'distance, time, pace, splits and how hard it felt, how it '
            'compares with your other runs, whether it was a race and its '
            'official time, and the session it was for. When you open Today, '
            'that day’s session and your last few days of running. When you '
            'open Plan, the week’s distances and what is left of it. When you '
            'open the coach after a week of your plan has ended, that week’s '
            'sessions and runs, how hard they felt, and the week to come. '
            'Your injury notes and your conversations are not part of these '
            'four.',
      ],
    ),
    LegalSection(
      paragraphs: <String>[
        'We never send your name, email, or account identifier, and we '
            'never send raw GPS traces or any place worked out from them. We '
            'also never send your heart rate, calories, step count or climb, '
            'the notes you write on a run, the name of a race, or your photo. '
            'One honest qualification: what you type goes as you wrote it. If '
            'you put your own name, a place or a heart rate into a message, '
            'or into the name of a regular run, you have sent it. We do not '
            'add it.',
        'We will not pretend the rest is anonymous: taken together it is '
            'health information about one person, and if you would rather it '
            'did not leave the app, do not use the coach.',
        'What your yes covers. Sending your training to OpenRouter, with '
            'your splits, how hard your runs felt, your plan and your injury '
            'notes, and your messages; the coach looking up earlier runs, '
            'plan weeks and best times on your phone to answer you; and the '
            'app sending training without you asking, to write your plan’s '
            'next week, a review of a finished run, a line on Today, a line on '
            'Plan and a check-in when a week ends. If you say no, the coach '
            'stays off and everything else works.',
        'Taking it back. You can withdraw it at any time in Settings › '
            'Privacy & legal. Nothing more is sent, what the coach wrote on '
            'your screens is deleted from your phone, and the coach asks '
            'again before its next request. Your plan, your runs and your '
            'conversations stay. What was already sent cannot be called back.',
        'What we control, and what we do not. Every request we make asks '
            'OpenRouter to route only to providers that do not keep or train '
            'on what we send. That setting is on for all of them, and it is '
            'the strongest control available to us. What we cannot do is '
            'audit the provider that ultimately serves a request, so treat '
            'that as a control we apply rather than a promise we can make for '
            'them. We will say so here if that ever changes.',
      ],
    ),
    LegalSection(
      heading: 'Where data is stored',
      paragraphs: <String>[
        'Your runs, plans and conversations live on your device, which is the '
            'copy the app actually works from — it records, reads and plans '
            'with no network at all. Data in transit is encrypted with '
            'HTTPS/TLS.',
        'If you turn on spoken cues, Run says each line in a voice that comes '
            'with the app, or hands it to your phone’s own voice to say. We '
            'receive nothing, and whether they are on is kept on your phone.',
      ],
    ),
    LegalSection(
      heading: 'Backing up is optional, and off until you ask',
      paragraphs: <String>[
        'Nothing about your training leaves your phone for our servers unless '
            'you turn on Back up my data in Settings. It starts off. With it '
            'off, we keep no copy: your training is on your phone, and in your '
            'phone’s own backup if it makes one, and deleting the app deletes '
            'it from the phone — which is the trade we let you make rather than '
            'make for you, because this is health information.',
        'Some things are not covered by that switch, because they are '
            'what an account is, or something you send us yourself, rather '
            'than training we keep: your email address, which we need to sign '
            'you in; your unit preference, which follows you to a new phone '
            'so the app opens in miles if that is how you left it; the date '
            'you gave the coach permission to send your training to the AI '
            'provider; whether backup is on or off for your account, and when '
            'that was set, once you have used the switch; and any coach reply '
            'you report. They are written when you sign in, change them or '
            'send them, whatever the backup switch says.',
      ],
      bullets: <String>[
        'Your runs (with any note you wrote on one, how hard it felt, and '
            'a race’s name), routes, splits, plans and coach conversations '
            'are copied to our Supabase project in eu-west-1 (Ireland). Heart '
            'rate and energy from Apple Health, and what the coach writes on '
            'your screens, are not.',
        'Signing in on a new phone pulls them back down, so a lost or replaced '
            'device does not lose your training. The restore only ever adds — '
            'it will not overwrite anything already on the new phone.',
        'Turning it back off deletes your training data from our servers, '
            'for your whole account. Backup stops on every phone signed in to '
            'it, and our server refuses what any of them sends until you turn '
            'it on again. Your phones keep their own copies. If you turn it '
            'off with no signal, that phone stops at once and the rest '
            'happens when it is next online with the app open. It counts then '
            'even if you had turned backup on from another phone in between. '
            'Your account itself, and the usage records described under '
            'Retention, are not part of that: use Delete account for those.',
        'Saying no on a phone that was not backing up is about that phone '
            'only.',
      ],
    ),
    // After the bullets, as it is in docs/privacy-policy.md. The in-app copy
    // stopped at "Nothing about your training leaves your phone for our
    // servers unless you turn on Back up my data", which read as covering the
    // coach as well, and the coach's requests go through our server whatever
    // the switch says.
    LegalSection(
      paragraphs: <String>[
        'The AI requests described above are a separate thing and happen '
            'either way: the coach cannot answer without sending your training '
            'context, so using the coach, once you have given it permission, '
            'sends it whether or not backup is on.',
      ],
    ),
    LegalSection(
      heading: 'Sharing with our lifting app',
      paragraphs: <String>[
        'Our Supabase project is shared with our lifting app '
            '$kPlatformName: Lift, and one login serves both. Each app’s own '
            'data lives in its own area, separated per user by row-level '
            'security, and neither app can read the other’s.',
        'One thing does cross, and it is worth naming: when a run is backed '
            'up, a short summary of it — the date, how long it lasted, how far '
            'it went, and how hard it felt — is copied into a shared activity '
            'feed on your account, alongside your lifting sessions. It exists '
            'so that one app can show you a complete picture of a week’s '
            'training. It is readable only by you, holds no route and no '
            'conversation, and is deleted with the run it came from.',
      ],
    ),
    LegalSection(
      heading: 'Your rights',
      paragraphs: <String>[
        'Under UK GDPR you can access, correct, export, or delete your '
            'data, and withdraw consent. Turning off Back up my data '
            'withdraws consent to storing your training on our servers, for '
            'your account and every phone signed in to it, and deletes what '
            'is already there; your phones keep their copies. Coach and AI, '
            'in Settings › Privacy & legal, withdraws your permission for the '
            'coach to send anything to the AI provider; nothing more is sent, '
            'what the coach wrote on your screens is deleted from your phone, '
            'and the coach asks again before it next would send. Delete '
            'account removes every record this app holds for you — runs, '
            'route points, splits, plans, sessions, your runner profile, your '
            'coach conversations and their summary, and any coach replies you '
            'reported.',
        'Three deliberate exceptions. Your usage records survive, because '
            'they are the meter that enforces fair-use limits and erasing '
            'them would let a deletion reset a spend cap; they hold no '
            'training data and nothing you wrote, and they are pruned after '
            '31 days regardless. Your login survives if our lifting app still '
            'holds data on it, as described below. And while your login '
            'survives, so does whether backup was on or off, so that another '
            'phone cannot put back what you deleted.',
        'Your phone’s copy is erased too, unless you switch that off. If '
            'you keep it, your runs stay on the phone with their routes, '
            'notes, race names, heart rate and how hard they felt, and so do '
            'your plans. The next account to sign in on that phone takes them '
            'over, and backs them up as its own if it turns backup on. Your '
            'coach conversations, what the coach remembered, what it wrote on '
            'your screens, your injury notes, the name the coach uses and '
            'your photo are removed from the phone.',
        'Workouts saved to Apple Health are not ours to delete. Remove '
            'them in the Health app.',
        'Deletion asks how much, because your login is your $kPlatformName '
            'account and it is shared with our lifting app $kPlatformName: '
            'Lift. Delete this app only, and we erase everything this app '
            'holds; your account survives so Lift keeps working. Delete your '
            'whole account, and everything Lift holds goes too, along with the '
            'login itself.',
        'One thing the narrow choice cannot promise: if Lift holds no data, '
            'there is nothing left for the account to be for, so it is removed '
            'as well. We tell you which happened rather than leaving you to '
            'find out.',
      ],
    ),
    LegalSection(
      heading: 'Retention',
      paragraphs: <String>[
        'We keep your data while your account is active, and deletion '
            'removes it immediately, except where we must retain limited '
            'records to meet legal obligations. What is only on your phone, '
            'such as heart rate from Apple Health, is kept with its run until '
            'you delete the run, erase the phone’s copy or delete the app. '
            'What the coach wrote on your screens goes when you withdraw its '
            'permission or sign out, and a review goes with its run. Two '
            'things expire on their own without you asking: usage records are '
            'pruned after 31 days, long enough for the monthly fair-use '
            'window and no longer; and coach conversations are kept so your '
            'coach remembers you between sessions, then pruned after 180 '
            'days, or sooner once there are more than 1,000 messages. The '
            'short rolling summary is what survives.',
      ],
    ),
    LegalSection(
      heading: 'Children',
      paragraphs: <String>[
        'The app is not directed at children under 16 and we do not knowingly '
            'collect their data.',
      ],
    ),
    LegalSection(
      heading: 'Contact',
      paragraphs: <String>['MGKCodes Ltd — run@mgkfitness.mgkcodes.com.'],
    ),
  ],
  footnote: 'Controller: MGKCodes Ltd. We note the date this policy changes.',
);
