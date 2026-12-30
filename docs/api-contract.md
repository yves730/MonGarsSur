# Contrat API du socle MVP

Ce contrat décrit l'implémentation initiale ; il ne signifie pas que les fonctionnalités sont déployées.
Les réponses JSON de succès utilisent `{ data: ... }` ; les listes peuvent ajouter `total`, `page` et `pageSize`.
Les erreurs renvoient 400 pour une validation refusée, 401 en l'absence d'authentification,
403 pour un accès administratif interdit, 404 pour une ressource absente,
429 pour une limite de débit atteinte et 503 si la configuration Supabase manque.
Aucune donnée présentée comme réelle n'est inventée en l'absence de configuration.
Les lectures publiques ne renvoient jamais les noms légaux privés, justificatifs, coordonnées clients ou notes privées.

## Accès public

- `GET /api/health` renvoie `{ data: { status: 'ok', configured: boolean } }`. `configured` indique la présence des paramètres serveur requis, pas une garantie de connexion effective.
- `GET /api/catalog` renvoie `{ data: { cities, neighborhoods, categories } }`. Champs des villes : id,name,slug,is_listed,accepts_requests. Champs des quartiers : id,city_id,name,slug,is_active. Champs des métiers : id,label,slug,is_active.
- `GET /api/artisans?city=<uuid>&neighborhood=<uuid>&category=<uuid>&page=1` renvoie `{ data: Artisan[], total, page, pageSize }`. Seuls les profils APPROVED et actifs couvrant des zones et métiers publiables sont inclus. Le filtre métier tient compte du métier principal et des métiers secondaires approuvés. L'éligibilité est revérifiée à la consultation du détail et au contact.
- `GET /api/artisans/:slug` renvoie `{ data: ArtisanDetail }` ou 404.
- Champs `Artisan` : id,slug,public_name,bio,experience_years,indicative_pricing,primary_category_id,primary_neighborhood_id,whatsapp_phone,identity_checked,professional_document_checked,sponsored,rating_avg,rating_count,photos (chaînes contenant les URL publiques). Le détail ajoute reviews (display_name,rating,published_comment,created_at), category_ids et neighborhood_ids. Le téléphone est volontairement un contact professionnel public pour les profils publiés.
- `POST /api/requests` reçoit en JSON client_name,client_whatsapp,category_id,neighborhood_id,description. La photo est reportée tant que le téléversement sécurisé n'est pas implémenté. Réponse 201 `{ data: { reference } }`, sans coordonnées clients. Limites : nom de 2 à 100 caractères, téléphone normalisé, description de 10 à 2 000 caractères. Le serveur vérifie que le métier est actif et la ville ouverte aux demandes.
- `POST /api/artisan-applications` est prévu en multipart avec public_name,legal_name,whatsapp_phone,bio,experience_years,indicative_pricing,primary_category_id,primary_neighborhood_id,category_ids et neighborhood_ids sous forme de tableaux JSON ; cni_front,cni_back,selfie sont des images obligatoires, profile_photo/work_photo sont facultatifs. Aucun champ d'approbation ou de droit commercial n'est accepté. Réponse prévue : 201 `{ data: { reference } }`. Cette route reste désactivée (503) tant que la validation sécurisée des fichiers n'est pas disponible.
- `POST /api/reports` reçoit en JSON artisan_id,reporter_contact,reason,description. Réponse 201 `{ data: { received: true } }`, sans suspension automatique.
- `POST /api/reviews` reçoit en JSON token,rating,display_name,comment. La consommation de l'invitation est atomique via une fonction SQL RPC ; aucune requête GET ne consomme d'invitation. Réponse 201 `{ data: { received: true } }`.

## Administration

L'accès exige un jeton Supabase transmis en Bearer. Le serveur vérifie `getUser` et l'appartenance active dans `admin_memberships` ; toutes les actions administratives exigent un JWT `aal2` validé via Supabase. Les rôles des métadonnées publiques ne sont jamais considérés comme une autorisation. Après contrôle, l'API utilise le rôle de service exclusivement côté serveur. Les modifications exigent du JSON et un jeton Bearer ; un cookie seul ne suffit pas.
- `GET /api/admin/dashboard` renvoie `{ data: { artisans, requests, reports } }`, uniquement des comptes agrégés.
- `GET /api/admin/artisans` renvoie `{ data: ... }`, une liste privée réservée aux administrateurs.
- `GET /api/admin/requests` renvoie `{ data: ... }`, une liste privée réservée aux administrateurs.
- `GET /api/admin/catalog` inclut les lignes inactives des référentiels.
- `POST /api/admin/catalog/:kind` (`cities`,`neighborhoods`,`categories`) reçoit les champs JSON name/label/slug et indicateurs adaptés ; réponse 201 `{ data: row }`.
- `PATCH /api/admin/catalog/:kind/:id` accepte uniquement les champs configurables explicitement autorisés et validés ; réponse `{ data: row }`. Un quartier existant ne peut pas être déplacé vers une autre ville.
- `POST /api/admin/documents/:id/url` renvoie une URL signée valable 60 secondes après vérification MFA. L'accès est journalisé sans enregistrer l'URL.

## Cohérence avec la base de données

Toutes les tables métier sont dans le schéma `public`, avec RLS activée et droits sur les tables/séquences retirés à `anon` et `authenticated`. Les clients ne lisent ni n'écrivent directement en base : Nitro utilise le rôle de service, sélectionne explicitement les champs publics et contrôle les autorisations administratives. Les données sensibles sont dans des tables distinctes des profils publics, même si elles partagent le schéma `public`. Aucun schéma exposé personnalisé n'est nécessaire.
Les profils artisans comprennent status,is_active,whatsapp_phone et les clés étrangères principales ; les champs privés d'identité et de documents sont séparés. Les badges publics sont calculés depuis les contrôles courants approuvés et les abonnements payés actifs. Sans preuve de contrôle, la valeur d'un badge est fausse, jamais supposée vraie.

Les routes non implémentées doivent être documentées explicitement et ne doivent pas être présentées comme fonctionnelles dans l'interface.
