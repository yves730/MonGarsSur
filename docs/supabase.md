# Socle Supabase

Il s’agit d’un socle de base de données versionné pour les exigences corrigées de
la version 1.1 et `docs/api-contract.md`, et non d’un service déployé ni d’une
affirmation d’aptitude à la production. Aucun projet hébergé, identifiant d’accès,
utilisateur réel ou ressource de paiement n’est créé.

## Fichiers et installation

- `supabase/config.toml` : configuration locale minimale de Supabase, PostgreSQL 17, authentification multifacteur (MFA) TOTP, inscription depuis le navigateur désactivée.
- `supabase/migrations/20261229000100_foundation.sql` : 22 tables métier, contraintes, index, sécurité au niveau des lignes (RLS) et droits d’accès.
- `supabase/migrations/20261229000200_guards_and_rpcs.sql` : contrôles des processus métier et les deux RPC serveur.
- `supabase/migrations/20261229000300_storage.sql` : séparation des compartiments privés et publics, limites de taille et de types MIME.
- `supabase/seed.sql` : uniquement les villes, quartiers et catégories proposés, ainsi qu’une offre Top Profil inactive.
- `supabase/tests/foundation.sql` : assertions SQL dont toutes les opérations sont annulées, destinées à une base jetable contenant les données initiales.
- `supabase/tests/check-foundation.mjs` : exécuteur PostgreSQL/WASM isolé facultatif utilisant un paquet PGlite installé à l’extérieur ; aucune dépendance applicative n’est ajoutée.

Lorsque Docker Desktop ou Podman est disponible, utiliser l’interface en ligne de
commande Supabase depuis la racine du dépôt. Windows PowerShell peut nécessiter
`npx.cmd` plutôt que `npx` :

```powershell
npx.cmd supabase start
npx.cmd supabase db reset
npx.cmd supabase db lint --local --level warning
```

`db reset` détruit la base de développement locale. Ne jamais utiliser cette
procédure sur un projet de production lié. Appliquer les migrations relues à un
projet de préproduction distinct avant toute mise en production ; ne pas rejouer
aveuglément le SQL d’initialisation ou les données initiales sur des données de
production existantes. Cette modification ne comprend ni liaison de projet ni
envoi de migrations à distance.

Les données initiales peuvent être rejouées sans risque grâce à leurs UUID fixes
et n’écrasent pas les modifications des administrateurs. Yaoundé et Douala sont
répertoriées, mais **n’acceptent pas de demandes** initialement. Les quartiers et
métiers sont des propositions pour le pilote, et non la preuve d’une couverture
effective par des artisans. L’offre Top Profil proposée à 3 000 FCFA pour 30 jours
reste inactive dans l’attente d’une validation commerciale. Aucune ligne d’artisan,
de vérification, d’avis, de compte, d’habilitation ou de paramétrage du service
n’est préchargée. Configurer les horaires d’ouverture, les coordonnées de contact,
la réception des demandes et les tarifs avant d’ouvrir le pilote.

## Modèle d’accès

Toutes les tables métier sont dans `public`, avec la RLS activée et **sans aucune
politique autorisant l’accès depuis le navigateur**. Tous les privilèges sur les
tables sont révoqués pour `PUBLIC`, `anon` et `authenticated` ; ces mêmes rôles ne
peuvent pas exécuter les fonctions du schéma `public`. La création de schémas leur
est également interdite. Tous les identifiants sont des UUID : ces migrations ne
créent donc aucune séquence. Pour le rôle propriétaire des migrations, les
privilèges par défaut révoquent l’accès client aux futures tables et séquences,
ainsi que l’exécution publique des RPC. Tout autre propriétaire de migrations
ultérieures doit définir des privilèges par défaut équivalents et activer
explicitement la RLS pour les nouvelles tables.

`service_role` dispose explicitement de l’accès aux tables métier et de l’exécution
des fonctions. Il contourne la RLS par conception. Les administrateurs, y compris
les propriétaires, n’ont **aucun accès direct aux tables avec leur JWT Supabase
personnel**. Nitro doit vérifier le jeton porteur avec `getUser` de Supabase,
valider le niveau MFA `aal2`, charger une ligne `admin_memberships` active, puis
seulement utiliser son client serveur distinct doté du rôle de service. Les points
d’accès publics doivent limiter leurs entrées et sorties à une liste explicite
d’éléments autorisés. Ne jamais exposer publiquement les résultats de `select('*')`.

Les permissions des tables empêchent les utilisateurs ordinaires de s’attribuer
une habilitation, de modifier les approbations ou les badges, ou d’activer des
abonnements. Elles ne protègent pas contre la fuite d’une clé de rôle de service
ou un point d’accès Nitro non sécurisé. Les changements d’habilitation doivent
être réservés, côté serveur, à un `OWNER` actif et vérifié, ou effectués par le
canal SQL privilégié des opérateurs. Il n’existe délibérément ni RPC de gestion des
habilitations accessible au navigateur, ni rôle dérivé de métadonnées Auth
modifiables par l’utilisateur. Ces migrations ne fournissent aucun point d’accès
HTTP de gestion des habilitations.

Pour `service_role`, seuls les ajouts sont autorisés dans `audit_logs` et
`contact_events`. La suppression de l’historique des vérifications, documents,
demandes, affectations, invitations, avis, paiements, abonnements, signalements et
pièces jointes aux signalements lui est également interdite. Les opérations de
conservation ou d’anonymisation approuvées nécessitent un canal distinct et
strictement contrôlé pour les opérateurs de la base ; ne pas régler la conservation
en accordant de larges droits de suppression au service HTTP. Les clés étrangères
utilisent `RESTRICT`, et non la suppression en cascade de l’historique métier.
Les comptes Auth liés ne peuvent pas simplement être supprimés tant que des clés
étrangères historiques les référencent en tant qu’auteurs.

## Premier propriétaire

Créer ou inviter une **personne physique nommément désignée** depuis le tableau de
bord de confiance de Supabase Auth ou les outils des opérateurs, puis utiliser
l’UUID réel de son utilisateur Auth. Configurer et vérifier la MFA TOTP dans la
propre session de cet utilisateur avant d’utiliser les routes d’administration.
Il n’existe ni mot de passe partagé, ni attribution automatique selon le domaine
de messagerie, ni utilisateur préchargé, ni route publique d’initialisation.

Dans l’éditeur SQL privilégié, vérifier l’identité par un canal indépendant, puis
remplacer la valeur de substitution ci-dessous par l’UUID réel `auth.users.id`.
Cette valeur de substitution n’est volontairement pas un UUID valide exécutable :

```sql
begin;
insert into public.admin_memberships (user_id, role, is_active)
select id, 'OWNER', true
from auth.users
where id = 'REPLACE_WITH_ACTUAL_AUTH_USER_UUID'::uuid;
-- Vérifier qu’exactement un compte, celui prévu, a été inséré avant de valider.
select user_id, role, is_active from public.admin_memberships;
commit;
```

Ne pas réexécuter cette procédure pour écraser une habilitation existante. L’ajout
d’administrateurs et les transferts de propriété nécessitent l’autorisation d’un
propriétaire authentifié et une entrée d’audit minimale. Révoquer l’accès en
désactivant l’habilitation plutôt qu’en supprimant les utilisateurs Auth
historiques. Protéger et contrôler séparément le canal SQL des opérateurs.

## Tables et invariants

| Domaine | Tables | Comportement important |
| --- | --- | --- |
| Catalogue | `cities`, `neighborhoods`, `categories`, `subscription_plans`, `service_settings` | Ville d’un quartier immuable, clés étrangères historiques, conditions d’offre à valeurs positives, paramètres d’horaires et de contact typés. Désactiver les lignes de catalogue référencées plutôt que les supprimer. |
| Artisans | `artisans`, `artisan_categories`, `artisan_neighborhoods` | Transitions de statut explicites ; couverture principale automatique ; les catégories secondaires ne peuvent pas dupliquer la catégorie principale et nécessitent un indicateur explicite d’approbation pour un usage public. |
| Vérification et médias | `artisan_verifications`, `artisan_documents`, `artisan_media` | Nom légal privé distinct ; une vérification courante par type ; décisions soumises à examen ; correspondance du propriétaire et du type des documents ; médias en attente privés ; au plus cinq photos de réalisations publiées et un portrait publié. |
| Demandes | `requests`, `request_assignments` | Contrôles de catégorie et de réception des demandes ; champs client privés ; tentatives d’affectation conservées ; une seule affectation acceptée ; cohérence différée avec l’artisan affecté à la demande. |
| Avis | `review_invitations`, `reviews` | Intervention correspondante terminée et confirmée ; une ligne d’invitation et un avis par demande ; jeton haché ; expiration, révocation et consommation atomique ; commentaire et note d’origine privés et immuables, contenu modéré distinct en sortie. |
| Commercial | `payments`, `subscriptions` | Référence de paiement unique par méthode et compte ; un paiement finance un abonnement ; correspondance de l’artisan et paiement confirmé ; conditions vendues immuables ; périodes de droits sans chevauchement ; le remboursement annule les droits. |
| Exploitation | `admin_memberships`, `reports`, `report_attachments`, `audit_logs`, `contact_events` | Aucune suspension automatique à partir des signalements ; cibles des signalements cohérentes ; preuves privées ; JSON d’audit borné et source de contact minimale sans champs de suivi des clients. |

`service_settings.weekly_hours` est un objet JSON dont les clés vont de `mon` à
`sun` ; chaque valeur est un tableau de plages
`{ "opens": "08:00", "closes": "18:00" }`. Un jour absent ou un tableau vide
signifie que le service est fermé. Les heures sont validées au format HH:MM et la
fermeture doit suivre l’ouverture ; les plages passant minuit doivent être
scindées. Les fermetures exceptionnelles sont un tableau de
`{ "date": "2027-01-01", "reason": "Jour férié" }` avec une date calendaire valide
et un motif de 1 à 200 caractères. Tous les horaires utilisent `Africa/Douala`.
Le chevauchement des plages et les textes explicatifs destinés au public doivent
encore être validés côté serveur et interface utilisateur. Aucun secret ne doit
figurer dans cette table.

L’approbation d’identité nécessite les métadonnées privées du recto et du verso de
la CNI et de l’autoportrait, un nom légal, le numéro de téléphone courant normalisé
avec sa date et heure de confirmation, ainsi que l’auteur et la date et heure de
l’examen. Les documents doivent exister et ne pas être marqués comme supprimés au
moment de la décision. Ce contrôle vérifie la complétude relationnelle, **pas la
présence réelle des fichiers, leur authenticité, le contenu des images ni
l’examen humain**. Une identité approuvée peut rester valide après la suppression
des fichiers dans le cadre de la politique de conservation. La révocation ou le
remplacement retire l’approbation du profil. Changer le numéro WhatsApp fait passer
un profil approuvé à `NEEDS_INFORMATION` et remplace l’ancienne identité ; rétablir
l’ancien numéro ne peut pas restaurer l’ancien badge. Pour changer l’identité
légale, remplacer l’ancienne vérification et créer une nouvelle vérification
`PENDING` plutôt que modifier un résultat approuvé. La réouverture d’un profil
`REJECTED`/`ARCHIVED` repart de `PENDING` et remplace les anciens contrôles.

Les badges, le statut sponsorisé et les notes **ne sont pas des colonnes
modifiables de la table des artisans**. Les lectures serveur doivent déduire les
badges d’identité et professionnels des vérifications courantes approuvées, le
statut sponsorisé d’un abonnement non annulé avec `starts_at <= now() < ends_at` et un
paiement confirmé, et les notes uniquement des avis `PUBLISHED`. L’absence de notes
publiées signifie `rating_avg: null`, `rating_count: 0`, et non une note nulle
inventée. Toujours appliquer les critères de statut et d’activation du profil, de
métiers actifs et approuvés et de zones couvertes visibles avant le classement
commercial, la restitution des détails et le contact WhatsApp. Filtrer sur
`artisan_categories.is_approved = true` ; les métiers secondaires non examinés
sont stockés, mais ne doivent pas être promus. Il n’existe aucune RPC ni vue
supplémentaire de lecture des profils publics.

Pour une réaffectation, verrouiller la demande, passer l’ancienne affectation
acceptée à `REPLACED`, ajouter et accepter la nouvelle tentative, puis mettre à
jour `requests.assigned_artisan_id` dans **une seule transaction SQL**. La
contrainte de cohérence différée est vérifiée à la validation de la transaction.
Des appels PostgREST séparés ne peuvent pas réaliser cette transaction ; un futur
point d’accès administratif d’affectation nécessite une RPC transactionnelle à
périmètre restreint ou une connexion serveur à la base prenant en charge les
transactions. Dès qu’une invitation existe, l’intervention terminée associée et sa
confirmation ne peuvent plus être réaffectées ou réécrites.

L’insertion d’un abonnement verrouille l’artisan et le paiement, vérifie l’offre
active et le montant confirmé exact, puis renseigne `sold_label`,
`sold_amount_fcfa`, `sold_duration_days`, `starts_at`, `ends_at`. Fournir
`artisan_id`, `plan_id`, `payment_id`, `activated_by` ; ne pas se fier aux copies
figées des conditions fournies par le client. Un renouvellement anticipé commence
à la dernière échéance acquise ; chaque durée est constituée de jours consécutifs
de 24 heures. Une contrainte d’exclusion empêche les chevauchements concurrents,
et l’unicité du paiement empêche un double crédit. Les changements de prix des
offres ne modifient pas les anciennes lignes. Un remboursement annule son
abonnement dans la transaction de mise à jour du paiement. Les exceptions,
remboursements partiels, prolongations compensatoires et raccourcissements de
renouvellements futurs nécessitent une politique opérateur explicitement auditée ;
aucun processus automatique d’ajustement commercial n’est fourni.

## Contrat des RPC serveur

Seul `service_role` peut exécuter ces deux fonctions auxiliaires de l’API. Toutes
deux sont `SECURITY INVOKER`, avec un chemin de recherche vide et des relations
métier qualifiées par leur schéma. Les fonctions internes de déclenchement ne
sont pas des RPC publiques pour les clients ; l’exécution de toutes les fonctions
du schéma `public` est révoquée pour `PUBLIC`, `anon`, `authenticated`.

```sql
public.create_public_request(
  p_client_name text,
  p_client_whatsapp text,
  p_category_id uuid,
  p_neighborhood_id uuid,
  p_description text
) returns json

public.submit_review(
  p_token_hash text,
  p_rating integer,
  p_display_name text,
  p_comment text
) returns json
```

`create_public_request` renvoie `{ "reference": "MGS-..." }`. Cette fonction retire
les espaces en début et fin du nom et de la description, contrôle leurs longueurs
respectives de 2 à 100 et de 10 à 2000 caractères, exige un téléphone international
correspondant à `^\+[1-9][0-9]{7,14}$` et refuse les catégories ou quartiers
inactifs, ainsi que les villes masquées ou n’acceptant pas de demandes. Le serveur
doit normaliser le téléphone avant l’appel. Cette structure correspond exactement
aux arguments RPC de la route Nitro. La référence est aléatoire et **n’autorise
jamais un accès privé**. Cette signature n’accepte ni téléversement de photo ni
clé d’idempotence. Les nouvelles tentatives peuvent créer des doublons ; la
déduplication bornée des demandes et l’idempotence restent à mettre en œuvre pour
le lancement, et ne constituent pas une garantie déjà implémentée. Les erreurs de
validation de la base utilisent SQLSTATE `23514` ; les convertir en une réponse de
validation sûre pour le client, sans exposer le SQL ni les détails privés.

`submit_review` renvoie `{ "received": true }`. Générer côté serveur un jeton brut
à forte entropie, le transmettre uniquement au client prévu et ne conserver que
son empreinte hexadécimale SHA-256 de 64 caractères en minuscules. Hacher le jeton
brut soumis avant l’appel RPC ; ne journaliser aucune de ces deux valeurs. La
fonction verrouille la demande et l’invitation, revérifie l’expiration, la
révocation, l’utilisation, le statut terminé, le client confirmé et la
correspondance de l’artisan, puis insère un avis `PENDING`. Le déclencheur
d’insertion consomme l’invitation dans la même transaction, y compris lors
d’insertions directes par un serveur de confiance. Un échec de validation annule
la consommation. Les verrous et les clés uniques empêchent chacun la création
d’un second avis. Les invitations invalides ou inutilisables renvoient le SQLSTATE
générique `22023` ; les contraintes de champs renvoient `23514`. Un aperçu ou une
requête GET ne doit jamais appeler cette RPC ni modifier `used_at`.

Une invitation inutilisée, expirée ou révoquée peut être réémise en modifiant
l’empreinte et l’expiration de **la ligne existante**, puis en effaçant
`revoked_at`, uniquement après son expiration ou sa révocation préalable. Les
jetons actifs ne peuvent pas être remplacés silencieusement. L’ancienne empreinte
devient alors invalide ; ne pas créer une seconde ligne ni réinitialiser une
invitation utilisée. Il n’existe ni envoi automatique d’invitations, ni point
d’accès de rotation, ni récupération du jeton brut.

## Contrat de stockage

| Compartiment | Visibilité | Limite | Types MIME autorisés |
| --- | --- | --- | --- |
| `artisan-documents` | Documents d’identité et professionnels privés | 5 MiB | JPEG, PNG, WebP |
| `request-photos` | Photo de demande privée | 1 MiB | JPEG, PNG, WebP |
| `report-attachments` | Preuves de signalement privées | 5 MiB | JPEG, PNG, WebP |
| `pending-media` | Images privées de candidature, de profil et de réalisations | 5 MiB | JPEG, PNG, WebP |
| `approved-media` | Uniquement les images publiques de profil et de réalisations explicitement approuvées | 5 MiB | JPEG, PNG, WebP |

Aucune politique de stockage ni aucun droit SQL sur les tables n’est ajouté pour
`anon` ou `authenticated`. Seul le client de service peut lister ou téléverser des
objets, signer des URL privées ou supprimer des objets. Le service géré Storage
maintient sa propre RLS sur les objets ; cette migration ne change pas leur
propriétaire et n’invente pas de politiques client. Ces droits restrictifs sont
destinés à un nouveau projet dédié ; examiner les autres consommateurs de Storage
avant toute réutilisation ailleurs.

Les URL connues des objets du compartiment public sont volontairement lisibles
sans session ; **les téléchargements publics ne dépendent pas d’un droit SELECT
anonyme sur `storage.objects`**. Ne pas y placer d’images en attente, de CNI,
d’autoportraits, de photos de demandes ou de preuves. Les noms
`artisan-documents`/`approved-media` du code de l’API correspondent à ces
compartiments. Ce sont les chemins des objets qui sont stockés, pas les URL
signées. Utiliser des chemins aléatoires limités à leur périmètre, et jamais des
noms, téléphones, jetons ou composants permettant de remonter l’arborescence du
système de fichiers.

Le serveur doit vérifier les signatures des fichiers, les décoder de manière sûre,
imposer des dimensions et quotas, retirer les métadonnées EXIF, redimensionner les
images publiques et rejeter les SVG et contenus actifs. Les déclarations MIME et
les limites des compartiments n’effectuent pas ces contrôles. La publication de
médias en attente nécessite une copie contrôlée côté serveur vers `approved-media`,
suivie d’une transaction de publication des métadonnées et d’un nettoyage des objets
orphelins en cas d’échec ; Storage et SQL ne forment pas une seule transaction
atomique. Les métadonnées d’approbation seules ne copient ni ne valident les octets.
Retirer ou suspendre un profil ne retire pas les images publiques déjà téléchargées
ou mises en cache ; supprimer ces objets et gérer le cache du CDN si leur retrait
est nécessaire. Une simple mise à jour d’une valeur d’énumération n’est ni une
suppression de fichier ni une purge du CDN.

L’accès aux documents privés doit d’abord vérifier l’habilitation administrative
active et la MFA, journaliser l’autorisation sans l’URL, puis signer uniquement le
compartiment et le chemin explicitement autorisés pour 60 secondes. Utiliser
`Cache-Control: no-store` ; les URL signées confèrent un droit d’accès à quiconque
les détient jusqu’à leur expiration. Ne pas les transmettre aux journaux, aux
outils d’analyse, aux robots d’exploration ni aux agents de service du navigateur
(`service workers`).

## Vérifications et lacunes avant lancement

La configuration de l’interface en ligne de commande Supabase a été acceptée,
mais `supabase status` n’a pas pu s’exécuter, car Docker/Podman est indisponible.
**Les migrations n’ont pas été exécutées sur une véritable base Supabase, un
service Auth ou un service Storage.**

Toutes les migrations et la réexécution des données initiales ont été exécutées
dans une instance PostgreSQL PGlite isolée avec des tables minimales de
substitution pour `auth.users` et Storage. Les assertions SQL avec annulation
couvrent la RLS et les droits, le refus effectif des lectures par `anon` et
`authenticated` et de l’auto-élévation de rôle, les RPC serveur, la validation de
réception des demandes et des téléphones, les contrôles d’identité et de documents,
la couverture, les invitations avec réutilisation et annulation, la cohérence des
affectations, les tarifs figés, le renouvellement anticipé et l’annulation lors du
remboursement. Il s’agit d’une véritable exécution SQL, mais **pas** d’une
vérification HTTP, JWT/MFA, des permissions gérées, de la chaîne de traitement des
images, des URL signées ou de connexions multiples concurrentes.

Pour répéter la vérification isolée sans ajouter de dépendance applicative,
installer `@electric-sql/pglite` dans un répertoire jetable et transmettre le
répertoire de son paquet :

```powershell
node supabase/tests/check-foundation.mjs C:/path/to/node_modules/@electric-sql/pglite
```

Lorsque Supabase fonctionne localement et que `psql` est installé, exécuter
`foundation.sql` uniquement sur une base jetable réinitialisée et contenant les
données initiales, avec `psql -v ON_ERROR_STOP=1 -f
supabase/tests/foundation.sql` et la configuration de connexion locale. Il s’agit
de simples assertions SQL, pas d’une suite pgTAP pour `supabase test db`.

Avant d’ouvrir le pilote :

- Exécuter la réinitialisation et l’analyse statique locales, ainsi que les tests de migration en préproduction sur les véritables schémas gérés ; vérifier de bout en bout les relations PostgREST, la conversion des erreurs de l’API et les droits du rôle de service.
- Tester par HTTP les sessions anonymes, les sessions authentifiées ordinaires et les sessions administratives avec MFA, y compris les URL signées expirées, le refus d’accès aux documents, les téléchargements de médias publics et la gestion des habilitations réservée aux propriétaires.
- Mettre plusieurs connexions en concurrence sur l’utilisation des invitations, la validation des paiements, l’activation des abonnements et le remplacement des affectations ; vérifier que les transactions abandonnées sont traitées de manière sûre et ne sont jamais relancées en produisant des effets en double.
- Ajouter des RPC ou connexions transactionnelles pour les processus administratifs, ainsi que des écritures d’audit pour les approbations, suspensions, réaffectations, modérations, paiements et changements de propriétaire. La table d’audit existe, mais l’audit générique des mutations n’est pas automatiquement implémenté.
- Mettre en œuvre une limitation durable du débit, des quotas de téléversement, l’idempotence des demandes et des nouvelles tentatives sûres. Aucune contrainte d’unicité du téléphone n’est imposée aux artisans ou aux clients pour remplacer une véritable gestion des doublons.
- Vérifier la chaîne de décodage des images, de retrait des métadonnées EXIF et de publication avant d’activer les candidatures et les téléversements. Ces migrations ne suffisent pas à sécuriser un point d’accès de téléversement.
- Mettre en œuvre les traitements de suppression : dossiers incomplets après 30 jours ; documents approuvés dans les 30 jours suivant la décision ; documents rejetés immédiatement ; photos de demandes trois mois après la clôture ; anonymisation des données personnelles des demandes après douze mois ; réexamen des preuves de signalement trois mois après résolution ; audit douze mois ; événements de contact détaillés quatre-vingt-dix jours. Il s’agit de politiques proposées nécessitant une confirmation juridique et des opérateurs, **pas de tâches planifiées installées par SQL**.
- Suivre les tentatives et échecs de suppression ainsi que les gels de conservation pour motif juridique à l’aide des champs des documents et preuves, nettoyer les objets orphelins ou en attente, et conserver un registre des suppressions préservant leur application après restauration. Une ligne portant `deleted_at` ne prouve pas la suppression dans Storage ou dans les sauvegardes.
- Confirmer les règles de conservation des paiements et de remboursement, les notices d’information, les pays d’hébergement, la durée de conservation des sauvegardes, les tests de restauration et la stratégie de sauvegarde des objets. Une sauvegarde SQL seule n’est pas une sauvegarde Storage ; réappliquer les décisions de suppression antérieures avant toute réouverture après restauration.

Ne pas utiliser de véritables documents d’identité ni de clés de production dans
les tests, la gestion de versions ou les environnements de prévisualisation.
Aucune de ces migrations n’établit la conformité juridique ni ne garantit la
compétence des artisans, la propriété du compte WhatsApp ou leur disponibilité
immédiate.
