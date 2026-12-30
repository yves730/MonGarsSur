# Implémentation de l'API serveur

## Configuration et limites de confiance

Paramètres requis exclusivement côté serveur : `NUXT_SUPABASE_URL`, `NUXT_SUPABASE_SERVICE_ROLE_KEY`.
Définir `NUXT_PUBLIC_SITE_URL` sur l'origine HTTPS canonique du déploiement ; localhost est réservé au développement.
Aucune clé privilégiée n'est exposée dans la configuration publique. Toutes les opérations métier utilisent le rôle de service côté serveur ;
les clients publics ou authentifiés n'ont aucun droit direct en base. Appliquer d'abord les migrations du projet.
Une configuration de base manquante produit une réponse 503 explicite, jamais des données d'API simulées ou inventées.
`GET /api/health` vérifie la présence de configuration ; il ne certifie ni la connexion à la base ni l'aptitude à la production.

Les réponses API utilisent `no-store`, `no-referrer`, `noindex` et `nosniff`. Aucun en-tête CORS autorisant une origine n'est émis.
Les soumissions JSON publiques exigent un `Origin` correspondant exactement à l'origine configurée du site et refusent les métadonnées Fetch indiquant une requête intersites.
Les clients autres que les navigateurs doivent également envoyer cette origine. Il s'agit d'une défense CSRF/CORS, pas d'une authentification contre les robots.
Les champs inconnus sont rejetés. Le JSON est limité à 16 Kio réellement lus dans le flux, y compris pour les requêtes à transfert fragmenté.
Aucune route ne journalise les corps, téléphones clients, jetons d'avis, chemins documentaires ou URL signées.
Les journaux de l'infrastructure doivent aussi masquer les autorisations et URL sensibles ; l'interface devrait conserver les jetons d'avis dans le fragment d'URL.

## Routes publiques implémentées

- `GET /api/health` : réponse conforme au contrat, vérification de la présence de configuration uniquement.
- `GET /api/catalog` : villes publiées, quartiers actifs de ces villes et métiers actifs.
- `GET /api/artisans` : filtres UUID city/neighborhood/category ; page par défaut 1, pageSize par défaut 12, maximum 50. Le total compte les profils éligibles après filtrage.
- `GET /api/artisans/:slug` : revérifie approbation, activité et éligibilité aux référentiels à chaque requête ; 404 pour les profils retirés ou non éligibles. Renvoie au maximum les 50 derniers textes d'avis publiés ; rating_count et la moyenne couvrent tous les avis publiés dans les limites du pilote.
- `POST /api/requests` : JSON strict, téléphone normalisé, texte uniquement. Appelle `create_public_request(p_client_name,p_client_whatsapp,p_category_id,p_neighborhood_id,p_description)` et renvoie seulement `reference`. La fonction impose un métier et un quartier actifs ainsi qu'une ville publiée acceptant les demandes. Elle ne déduplique PAS les nouvelles tentatives : une idempotence transactionnelle persistante reste à implémenter avant pilote. Une réponse perdue ne doit pas être présentée comme pouvant être rejouée automatiquement sans risque.
- `POST /api/reports` : signalements ARTISAN uniquement ; JSON strict, téléphone du déclarant normalisé ou e-mail valide, artisan_id UUID obligatoire et cible approuvée active. Crée un signalement NEW sans changer le statut de l'artisan. Un signalement général sans cible n'est pas pris en charge ; l'interface ne doit pas présenter artisan_id comme facultatif.
- `POST /api/reviews` : JSON strict ; calcule l'empreinte SHA-256 du jeton d'invitation fourni, compatible base64url/hexadécimal. Seule cette empreinte est transmise à `submit_review(p_token_hash,p_rating,p_display_name,p_comment)`. La base vérifie atomiquement expiration, révocation et utilisation, consomme l'invitation et insère l'avis en attente. Aucune requête GET ne consomme de jeton.
- `POST /api/artisan-applications` : volontairement désactivée ; renvoie 503 avant lecture ou stockage du multipart. L'interface ne doit ni solliciter ni téléverser de CNI ou selfies par cette route.

Un profil éligible doit être APPROVED et actif, couvrir au moins un métier actif et un quartier actif dans une ville publiée. Les métiers principaux et secondaires ainsi que tous les quartiers couverts sont pris en compte. Une incohérence ville/quartier renvoie un résultat vide. Une ville peut rester consultable sans accepter de nouvelles demandes. Les références inactives sont retirées des tableaux de couverture du détail ; les clés étrangères principales restent les identifiants enregistrés dans le profil.

Les sorties publiques sont construites par une sélection explicite des champs. Les requêtes de vérification ne lisent que les colonnes d'éligibilité, jamais les noms légaux, motifs ou documents. Les badges exigent un contrôle courant APPROVED (`superseded_at IS NULL`). La mise en avant exige un abonnement non annulé, compris dans ses bornes temporelles exactes, et un paiement CONFIRMED du même artisan. Les notes comptent uniquement les avis PUBLISHED ; sans avis, la moyenne vaut null. Les médias doivent être PUBLISHED et appartenir au bucket public autorisé `approved-media`. Cinq images publiques au maximum sont renvoyées. Les métiers secondaires exigent `artisan_categories.is_approved = true`. Les sponsorisés sont prioritaires parmi les profils pertinents et éligibles, avec rotation quotidienne déterministe à priorité égale. Cela n'implique aucune garantie de disponibilité.

## Routes administratives implémentées

Chaque appel `/api/admin/**`, y compris en lecture, exige un jeton Bearer. Le serveur appelle Supabase `getUser(token)`, puis `getClaims(token)`, et exige le même sujet ainsi qu'un niveau vérifié `aal2`. Il contrôle également une appartenance OWNER/ADMIN actuellement active dans `admin_memberships`. Les métadonnées utilisateur et JWT décodés localement sans vérification n'autorisent jamais l'accès. Un cookie seul ne permet pas de modification. Les modifications JSON exigent application/json ; les demandes d'URL documentaire envoient `{}`.

- `GET /api/admin/dashboard` : comptes des artisans éligibles à l'annuaire, de toutes les demandes et de tous les signalements. Aucun détail de ligne privée dans la réponse.
- `GET /api/admin/artisans`, `/api/admin/requests`, `/api/admin/reports` : page/pageSize bornés (25 par défaut, 50 maximum), total exact et champs explicitement sélectionnés. Demandes et signalements contiennent volontairement les informations clients privées nécessaires à l'exploitation, réservées aux administrateurs autorisés. La liste artisans exclut les données de vérification et documents.
- `GET /api/admin/catalog` : inclut les références inactives.
- `POST /api/admin/catalog/:kind`, `PATCH /api/admin/catalog/:kind/:id` : villes, quartiers et métiers uniquement. Liste stricte des champs name/label/slug/indicateurs/sort_order et noms d'icônes métiers limités. Aucun déplacement de quartier : créer une nouvelle entrée. Pas de suppression définitive DELETE : désactiver. Une tentative est journalisée avant modification ; journal et modification ne font PAS partie d'une transaction SQL unique. Le journal atteste donc d'une tentative, pas d'un succès.
- `POST /api/admin/documents/:id/url` : URL de 60 secondes après MFA et contrôle d'appartenance active ; recherche par UUID, rejet des documents supprimés ou au-delà de leur conservation, bucket limité à `artisan-documents`. Journalise l'accès autorisé (identifiants document/auteur uniquement) avant émission. L'URL est utilisable par son détenteur jusqu'à expiration ; ne pas la mettre en cache ni dans les logs.

## Limites du pilote et fonctionnalités manquantes

La limitation de débit est en mémoire, locale au processus, par fenêtre d'une minute : demandes/signalements 5, avis 10 ; administration 120 par utilisateur et adresse de connexion. Les réponses exposent limite, restant et portée, avec Retry-After sur 429. L'identité réseau correspond à la connexion réellement reçue, JAMAIS à un X-Forwarded-For non fiable. Derrière un proxy inverse, les utilisateurs partagent donc ce quota réseau. Plusieurs processus ou redémarrages ne partagent pas l'état. Ce n'est pas une protection antispam de production : prévoir une limite distribuée ou en périphérie de confiance avant exposition publique. La structure est limitée à 10 000 clés et refuse les nouvelles clés à saturation.

L'agrégation annuaire/référentiels est explicitement bornée pour le pilote : pages de base de 500 lignes et maximum de 5 000 lignes par table/requête participante. Un dépassement produit une erreur 503 explicite, pas une troncature silencieuse. Configurer la limite de lignes API Supabase à au moins 500. Les lectures entre tables ne constituent pas un instantané transactionnel unique. Remplacer cette projection par une fonction RPC indexée pour un déploiement plus important et des garanties renforcées lors de modifications concurrentes. Aucun cache serveur de réponse n'est utilisé : une lecture ultérieure normale du détail/contact observe la suspension immédiatement.

Non implémentés : photos des demandes ; décodage sécurisé des images, contrôle de signature/dimensions et retrait EXIF ; inscription ; téléversements privés/publics ; nettoyage des fichiers orphelins ; approbation/suspension/modification des profils ; affectations ; émission des invitations et modération ; écritures paiements/abonnements ; gestion des appartenances ; tâches de conservation ; édition des horaires ; suivi des contacts ; suppression/récupération documentaire. Les opérations administratives absentes renvoient 404. Ces routes ne constituent pas le MVP opérationnel complet.

Avant un pilote avec données réelles : tester les permissions et RPC Supabase effectifs, la confidentialité des buckets, la MFA avec de vrais jetons vérifiés, l'expiration documentaire, la déduplication des nouvelles tentatives et la consommation concurrente des invitations. Appliquer les limites d'hébergement, protections anti-abus de confiance, masquage des logs, décisions de confidentialité/conservation et procédures de récupération. Les tests unitaires ne démontrent pas ces propriétés du déploiement.

## Vérifications

Les tests unitaires serveur sont dans `tests/backend/`. Ils couvrent normalisation/refus des téléphones, rejet des champs inconnus, limites de validation et pagination, refus du déplacement de quartier, retrait des champs privés, éligibilité des contrôles courants, bornes des abonnements/paiements, notes publiées uniquement, contrôle MFA/appartenance, éligibilité annuaire, filtrage des médias et dépassement explicite de capacité. Les doublures de base et d'authentification vérifient les décisions du serveur, pas les droits Supabase réels ni la vérification effective des signatures de jetons.
Exécuter `npm.cmd test -- tests/backend` et `npm.cmd run typecheck` après installation des dépendances et préparation Nuxt. Les tests d'intégration réels nécessitent un environnement Supabase isolé avec migrations appliquées ; aucune pièce d'identité réelle ni aucun secret ne doit figurer dans les jeux de test.
