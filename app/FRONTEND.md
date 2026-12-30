# Périmètre de l'interface

L'application Nuxt 4 se trouve dans `app/` ; la configuration racine charge
`app/assets/css/main.css`. Les illustrations et icônes sont des SVG locaux.
Aucune police, solution d'analyse d'audience, banque d'illustrations ou ressource d'interface externe n'est nécessaire.

## Fonctionnalités implémentées

- `/` : annuaire rendu côté serveur, filtres ville/quartier/métier fournis par l'API,
  pagination, résultats publics réels uniquement et états vide/indisponible.
- `/artisans/[slug]` : détail issu de l'API publique, photos et avis publiés, explications
  des badges et nouvelle vérification du profil avant préparation du lien WhatsApp.
- `/demande`, `/signaler`, `/avis` : envoi JSON conforme au contrat, validation navigateur,
  état d'envoi, saisie préservée en cas d'échec et confirmation après succès de l'API uniquement.
- `/devenir-artisan` : présentation du parcours proposé, avec collecte documentaire
  explicitement indisponible. Aucun téléversement ou dépôt de dossier non pris en charge.
- `/confidentialite`, `/conditions` : brouillons clairement identifiés. L'exploitant,
  les contacts officiels, l'hébergement et les règles de conservation restent à confirmer.
- `/admin` : connexion Supabase par mot de passe côté navigateur uniquement, inscription,
  demande de code et vérification TOTP, contrôle aal2, agrégats autorisés côté serveur
  et édition des villes/quartiers/métiers. Les autres fonctions sont indiquées comme
  restant à réaliser, sans simulation.

## Authentification et données privées

Le navigateur utilise uniquement `runtimeConfig.public.supabaseUrl` et `supabaseAnonKey`.
L'interface ne demande ni ne consulte la clé privilégiée serveur. Le client Supabase
est créé après montage dans une fonction de composition propre au composant, jamais
dans une instance serveur partagée. Les requêtes administratives transmettent le jeton
courant en Bearer ; l'API reste responsable de l'appartenance administrative et du contrôle aal2.

La persistance de session navigateur par défaut de Supabase est activée. Un script
compromis ou un poste partagé peut exposer cette session. Utiliser un poste de confiance
et se déconnecter après usage. Le QR est affiché comme image, jamais comme HTML injecté.
Les secrets d'inscription MFA restent uniquement en mémoire du composant et sont effacés
après vérification ou déconnexion.

Les réponses administratives privées sont récupérées dans le navigateur avec
`cache: no-store`, jamais via `useFetch` côté serveur ou un état Nuxt partagé.
Les chargements du tableau de bord en cours sont ignorés après changement de session.
Aucun service worker, cache privé, lecteur de justificatifs, stockage personnalisé
de jetons ou affichage public de pièces d'identité privées n'est ajouté.

Les liens d'avis utilisent `/avis#token=...` : le fragment n'est pas transmis par
la requête HTTP. Le jeton est lu après montage, retiré de l'URL visible avec
`history.replaceState`, puis envoyé uniquement dans le corps POST. Les jetons
dans la chaîne de requête sont refusés et effacés de l'affichage ; les anciens
liens de ce type ne doivent pas être émis, car leur requête HTTP contient déjà
le secret. Ouvrir la page ne consomme pas l'invitation. Les journaux ne doivent
enregistrer ni les corps sensibles ni les autorisations.

## Limites d'intégration

L'API de signalement actuelle exige l'UUID d'un artisan publié ; le lien de signalement
de la fiche le préremplit. Un signalement général sans cible n'est pas pris en charge.
Les téléversements des photos de panne et dossiers ne sont pas proposés. L'interface
désactive l'envoi de demande lorsqu'aucune option active n'est disponible dans les référentiels.

Les boutons POST sont verrouillés pendant l'envoi et remplacés après succès ; aucun
rejeu automatique POST n'est configuré. Une réponse perdue après un enregistrement
réussi peut laisser le client dans l'incertitude. Le contrat ne prévoit ni clé
d'idempotence ni mécanisme de consultation ; une déduplication serveur reste nécessaire
avant de promettre une nouvelle tentative sans risque.

## Vérifications

Exécuter `npm run build` et `npm run typecheck` depuis la racine du dépôt. Une compilation
réussie ne prouve ni les permissions Supabase ni l'intégration MFA. Tester des référentiels
remplis, la pagination, le retrait de profil, les succès et refus mot de passe/MFA,
les autorisations administratives et les écritures réussies dans un environnement
dédié configuré avant ouverture du pilote. Aucune pièce d'identité réelle ne doit
figurer dans les données de prévisualisation ou de test.
