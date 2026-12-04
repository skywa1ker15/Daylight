/// Bundled legal documents shown in-app (privacy policy, terms of use).
///
/// The text describes what this build of Daylight actually does. Items in
/// [LegalContent.publisherPlaceholder] brackets must be completed by the
/// publisher before release; nothing here claims a certification or a
/// compliance status that has not been independently established.
library;

/// A titled section: paragraphs and optional bullet points.
class LegalSection {
  const LegalSection(this.heading, {this.paragraphs = const [], this.bullets = const []});

  final String heading;
  final List<String> paragraphs;
  final List<String> bullets;
}

class LegalDocument {
  const LegalDocument({required this.title, required this.summary, required this.sections});

  final String title;

  /// One-paragraph plain-language summary shown above the sections.
  final String summary;
  final List<LegalSection> sections;
}

abstract final class LegalContent {
  /// Marker for details only the publisher can supply.
  static const String publisherPlaceholder = '[To be completed by the publisher]';

  static const String _contact =
      'Questions or requests about your data: $publisherPlaceholder — publisher name, postal address '
      'and a contact email address.';

  static const LegalDocument privacy = LegalDocument(
    title: 'Privacy policy',
    summary: 'Daylight is designed to work entirely on your device. You don\'t need an account, we don\'t '
        'show ads, and we don\'t sell your data. Cloud features, analytics and crash reports are optional '
        'and only active when you choose them.',
    sections: [
      LegalSection(
        'Who we are',
        paragraphs: [
          'Daylight is a habit, routine and daily-planning app for Android. This policy explains what '
              'information the app handles, where it is stored and the choices you have.',
          'Effective date: $publisherPlaceholder',
          _contact,
        ],
      ),
      LegalSection(
        'Data stored on your device',
        paragraphs: [
          'Everything you create is stored in a local database (SQLite) inside the app\'s private storage '
              'on your phone. This works without an account and without an internet connection. It includes:',
        ],
        bullets: [
          'Your profile: an optional display name, onboarding answers (goals and interests), preferred '
              'morning and evening times, theme, accent colour and time zone.',
          'Habits, their schedules and completion history.',
          'Routines, their steps and routine runs.',
          'Daily tasks and Daily Reset reflections, including any text you write.',
          'App settings such as reminder and privacy choices.',
          'If you subscribe, a cached copy of your subscription status. Purchase tokens are kept only as a '
              'one-way SHA-256 reference, never in raw form.',
        ],
      ),
      LegalSection(
        'Accounts (optional)',
        paragraphs: [
          'You can use Daylight as a guest. If you create an account or sign in, authentication is handled '
              'by Firebase Authentication (Google). Depending on how you sign in, Firebase processes your '
              'email address and password, or your Google account identifier, email address and name. '
              'Passwords are handled by Firebase and are never stored by Daylight.',
        ],
      ),
      LegalSection(
        'Cloud backup and sync (Daylight Plus)',
        paragraphs: [
          'When you are signed in and have an active Daylight Plus subscription, the data listed under '
              '"Data stored on your device" is copied to Cloud Firestore (Google Firebase) so it can be backed '
              'up and synced between your devices. Each user\'s data is stored under their own account and '
              'access rules restrict it to that signed-in account. Data is sent over encrypted connections.',
          'If you are not signed in, or do not have Daylight Plus, nothing you create is uploaded.',
        ],
      ),
      LegalSection(
        'Purchases',
        paragraphs: [
          'Daylight Plus is sold through Google Play Billing. Payment details are handled by Google; '
              'Daylight never sees your card or payment information. To activate your subscription, the '
              'purchase token from Google Play is sent to our server functions, which verify it with Google '
              'Play and record your subscription status (product, status and expiry date) against your account.',
        ],
      ),
      LegalSection(
        'Analytics and crash reports (off by default)',
        paragraphs: [
          'Daylight can send usage analytics (Firebase Analytics) and crash reports (Firebase Crashlytics) to '
              'help improve the app. Both are off until you switch them on in Settings → Data & privacy, and you '
              'can switch them off again at any time. They are only available in builds where Firebase is set up.',
          'When enabled, these services may collect device information (such as model and OS version), app '
              'version, app interaction events and, for crashes, technical diagnostic data. Reports are designed '
              'to exclude your habit names, reflections and other content you write.',
        ],
      ),
      LegalSection(
        'Notifications',
        paragraphs: [
          'Reminders are scheduled locally on your device using Android notifications. They are not sent '
              'from a server, and you can turn them off in the app or in Android settings.',
        ],
      ),
      LegalSection(
        'What we don\'t do',
        bullets: [
          'We don\'t show advertising and don\'t use advertising identifiers.',
          'We don\'t sell your personal data or share it with data brokers.',
          'We don\'t access your contacts, location, camera, microphone or photos.',
        ],
      ),
      LegalSection(
        'Third-party service providers',
        paragraphs: [
          'Optional cloud features rely on Google services: Firebase Authentication, Cloud Firestore, Cloud '
              'Functions, Firebase Analytics, Firebase Crashlytics and Google Play Billing. Their processing is '
              'governed by Google\'s own terms and privacy policies. Data stored with these services may be '
              'processed in countries other than your own. Server region: $publisherPlaceholder',
        ],
      ),
      LegalSection(
        'Your choices and rights',
        bullets: [
          'Export: Settings → Data & privacy → "Export all my data" creates a JSON file with everything '
              'Daylight stores about you on this device.',
          'Delete device data: "Delete all data on this device" permanently removes everything stored locally.',
          'Delete your account: Settings → Account → "Delete account" deletes your account and the cloud '
              'data stored for it.',
          'Withdraw consent: analytics and crash reporting can be turned off at any time.',
          'Depending on where you live, you may have additional rights to access, correct or delete your '
              'data. Contact us using the details above.',
        ],
      ),
      LegalSection(
        'Retention',
        paragraphs: [
          'Local data stays on your device until you delete it or uninstall the app. Cloud data is kept while '
              'your account exists and is deleted when you delete your account. Subscription records may be kept '
              'for as long as needed to meet legal and accounting obligations: $publisherPlaceholder',
        ],
      ),
      LegalSection(
        'Children',
        paragraphs: [
          'Daylight is not directed at children. Minimum age: $publisherPlaceholder',
        ],
      ),
      LegalSection(
        'Changes to this policy',
        paragraphs: [
          'If this policy changes, the updated version will be published in the app with a new effective date.',
        ],
      ),
    ],
  );

  static const LegalDocument terms = LegalDocument(
    title: 'Terms of use',
    summary: 'Daylight helps you build habits and plan your day. It\'s free to use, with an optional '
        'Daylight Plus subscription billed through Google Play. Please use it responsibly — it isn\'t '
        'medical or professional advice.',
    sections: [
      LegalSection(
        'About these terms',
        paragraphs: [
          'These terms apply to your use of the Daylight app. By using the app you agree to them. '
              'Provider: $publisherPlaceholder',
          'Effective date: $publisherPlaceholder',
        ],
      ),
      LegalSection(
        'Using Daylight',
        paragraphs: [
          'Daylight is provided for personal, non-commercial use. You can use it without an account; your '
              'data is then stored only on your device. You are responsible for keeping your device and any '
              'account credentials secure.',
        ],
      ),
      LegalSection(
        'Daylight Plus',
        bullets: [
          'Daylight Plus is an optional auto-renewing subscription purchased through Google Play. Price, billing '
              'period and any free trial are shown by Google Play before you confirm the purchase.',
          'Billing, renewals, cancellations and refunds are handled by Google Play under Google Play\'s terms. '
              'You can cancel at any time in Google Play; access continues until the end of the paid period.',
          'Cloud backup and sync require an account and an active subscription.',
          'If your subscription ends, your data is never deleted. Items above the free limits stay visible and '
              'editable, but creating new ones beyond the limits requires Daylight Plus.',
        ],
      ),
      LegalSection(
        'Your content',
        paragraphs: [
          'Your habits, routines, tasks and reflections belong to you. You can export or delete them at any '
              'time from Settings → Data & privacy. We only process your content to provide the app\'s features, '
              'as described in the privacy policy.',
        ],
      ),
      LegalSection(
        'Not professional advice',
        paragraphs: [
          'Daylight is a personal organisation tool. It does not provide medical, psychological, fitness or other '
              'professional advice. Consult a qualified professional for advice about your health or wellbeing.',
        ],
      ),
      LegalSection(
        'Availability',
        paragraphs: [
          'We work to keep Daylight reliable, but the app and its optional cloud features are provided "as is" '
              'and may occasionally be unavailable or change. Keep your own export if your data is important to you.',
        ],
      ),
      LegalSection(
        'Limitation of liability',
        paragraphs: [
          'To the extent permitted by law, the publisher is not liable for indirect or consequential losses '
              'arising from use of the app. Nothing in these terms limits rights you have under consumer '
              'protection law that cannot be excluded.',
        ],
      ),
      LegalSection(
        'Ending use',
        paragraphs: [
          'You can stop using Daylight at any time by deleting your data and uninstalling the app. You can '
              'delete your account from Settings → Account.',
        ],
      ),
      LegalSection(
        'Governing law and contact',
        paragraphs: [
          'Governing law: $publisherPlaceholder',
          _contact,
        ],
      ),
    ],
  );

  /// SIL Open Font License 1.1 notice for the bundled Inter typeface.
  static const String interLicense = '''Copyright (c) 2016 The Inter Project Authors (https://github.com/rsms/inter)

This Font Software is licensed under the SIL Open Font License, Version 1.1.
This license is copied below, and is also available with a FAQ at:
https://openfontlicense.org

-----------------------------------------------------------
SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007
-----------------------------------------------------------

PREAMBLE
The goals of the Open Font License (OFL) are to stimulate worldwide development of collaborative font projects, to support the font creation efforts of academic and linguistic communities, and to provide a free and open framework in which fonts may be shared and improved in partnership with others.

The OFL allows the licensed fonts to be used, studied, modified and redistributed freely as long as they are not sold by themselves. The fonts, including any derivative works, can be bundled, embedded, redistributed and/or sold with any software provided that any reserved names are not used by derivative works. The fonts and derivatives, however, cannot be released under any other type of license. The requirement for fonts to remain under this license does not apply to any document created using the fonts or their derivatives.

DEFINITIONS
"Font Software" refers to the set of files released by the Copyright Holder(s) under this license and clearly marked as such. This may include source files, build scripts and documentation.

"Reserved Font Name" refers to any names specified as such after the copyright statement(s).

"Original Version" refers to the collection of Font Software components as distributed by the Copyright Holder(s).

"Modified Version" refers to any derivative made by adding to, deleting, or substituting -- in part or in whole -- any of the components of the Original Version, by changing formats or by porting the Font Software to a new environment.

"Author" refers to any designer, engineer, programmer, technical writer or other person who contributed to the Font Software.

PERMISSION & CONDITIONS
Permission is hereby granted, free of charge, to any person obtaining a copy of the Font Software, to use, study, copy, merge, embed, modify, redistribute, and sell modified and unmodified copies of the Font Software, subject to the following conditions:

1) Neither the Font Software nor any of its individual components, in Original or Modified Versions, may be sold by itself.

2) Original or Modified Versions of the Font Software may be bundled, redistributed and/or sold with any software, provided that each copy contains the above copyright notice and this license. These can be included either as stand-alone text files, human-readable headers or in the appropriate machine-readable metadata fields within text or binary files as long as those fields can be easily viewed by the user.

3) No Modified Version of the Font Software may use the Reserved Font Name(s) unless explicit written permission is granted by the corresponding Copyright Holder. This restriction only applies to the primary font name as presented to the users.

4) The name(s) of the Copyright Holder(s) and the Author(s) of the Font Software shall not be used to promote, endorse or advertise any Modified Version, except to acknowledge the contribution(s) of the Copyright Holder(s) and the Author(s) or with their explicit written permission.

5) The Font Software, modified or unmodified, in part or in whole, must be distributed entirely under this license, and must not be distributed under any other license. The requirement for fonts to remain under this license does not apply to any document created using the Font Software.

TERMINATION
This license becomes null and void if any of the above conditions are not met.

DISCLAIMER
THE FONT SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO ANY WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT OF COPYRIGHT, PATENT, TRADEMARK, OR OTHER RIGHT. IN NO EVENT SHALL THE COPYRIGHT HOLDER BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, INCLUDING ANY GENERAL, SPECIAL, INDIRECT, INCIDENTAL, OR CONSEQUENTIAL DAMAGES, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF THE USE OR INABILITY TO USE THE FONT SOFTWARE OR FROM OTHER DEALINGS IN THE FONT SOFTWARE.''';
}
