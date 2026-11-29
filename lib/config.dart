/// Projet Firebase du foyer (identifiants publics : la sécurité est assurée par
/// les règles Firestore, qui n'autorisent que les adresses ci-dessous).
library;

// Copier ce fichier en lib/config.dart et le remplir (lib/config.dart n'est jamais publié).

const firebaseApiKey = ''  // clé « Web API Key » de votre projet Firebase;
const firebaseProjectId = ''  // identifiant de votre projet Firebase;

/// Seules ces adresses peuvent créer un compte dans l'application.
const allowedEmails = <String>['adresse1@example.com', 'adresse2@example.com'];

/// Identifiant du budget partagé dans Firestore : budgets/main/…
const budgetId = 'main';

/// Version « hors ligne » à donner à des amis : fabriquée avec --dart-define=OFFLINE=true.
/// Aucune connexion, aucune synchronisation : les données restent sur le téléphone.
const offlineBuild = bool.fromEnvironment('OFFLINE');

bool get syncConfigured => !offlineBuild && firebaseApiKey.isNotEmpty && firebaseProjectId.isNotEmpty;
