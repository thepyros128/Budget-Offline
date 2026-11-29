/// The household's Firebase project (public identifiers: security is provided by
/// the Firestore rules, which only allow the addresses below).
library;

// Copy this file to lib/config.dart and fill it in (lib/config.dart is never published).

const firebaseApiKey = '';  // your Firebase project's Web API key
const firebaseProjectId = '';  // your Firebase project ID

/// Only these addresses can create an account in the app.
const allowedEmails = <String>['address1@example.com', 'address2@example.com'];

/// Id of the shared budget in Firestore: budgets/main/…
const budgetId = 'main';

/// "Offline" version to give to friends: built with --dart-define=OFFLINE=true.
/// No sign-in, no synchronization: the data stays on the phone.
const offlineBuild = bool.fromEnvironment('OFFLINE');

bool get syncConfigured => !offlineBuild && firebaseApiKey.isNotEmpty && firebaseProjectId.isNotEmpty;
