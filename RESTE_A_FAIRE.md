# MonGarsSûr : reste à faire

Ce document distingue ce qui existe réellement de ce qui reste nécessaire pour
un MVP exploitable. Le projet n'est pas encore ouvert au public.

## Déjà réalisé

- Application Nuxt / Vue 3 / TypeScript / Nitro avec interface française responsive.
- Annuaire, filtres dynamiques, fiches et préparation du contact WhatsApp.
- Formulaires texte de demande, signalement et avis sur invitation.
- Début du dashboard administrateur dans `app/pages/admin/index.vue` : connexion,
  authentification TOTP, compteurs et édition des villes, quartiers et métiers.
- Base Supabase distante : 22 tables métier, trois migrations appliquées et cinq buckets.
- Projet Supabase `sxscrsnwajrfepvtpmpl`, région `eu-west-1`, plan gratuit confirmé.
- RLS sur les 22 tables et absence de droits directs des clients sur les tables métier.
- Référentiels initiaux : deux villes, six quartiers, six métiers ; demandes fermées
  et offre commerciale inactive pendant la préparation.
- Tests : 58 tests unitaires réussis, vérification TypeScript, compilation et
  assertions SQL isolées réussies ; neuf routes vérifiées sur ordinateur et mobile.

## Priorité 1 : relier et sécuriser le déploiement

- [ ] Renseigner les variables serveur et publiques dans un `.env` local ignoré par Git,
  puis dans les secrets de l'hébergeur. Ne jamais publier de clé privilégiée.
- [ ] Créer un utilisateur administrateur nominatif via Supabase Auth, lui attribuer
  le rôle OWNER et vérifier sa MFA avec de vrais jetons.
- [ ] Restreindre la connexion MCP locale au seul projet après provisionnement.
- [ ] Examiner les droits effectifs hérités sur `storage.objects` et `storage.buckets` :
  les métadonnées distantes signalent encore des privilèges pour `anon` et
  `authenticated` malgré les révocations. Vérifier aussi les politiques RLS et
  les accès HTTP réels avant de déclarer le stockage privé validé.
- [ ] Tester l'intégration HTTP réelle : permissions, RPC, MFA, URL signées et expiration.
- [ ] Qualifier et corriger les dix alertes restantes de dépendances : neuf modérées
  et une élevée. Aucune alerte critique après mise à jour de Vitest.
- [ ] Mettre en place une limitation de débit fiable derrière l'hébergeur ; le
  limiteur actuel est uniquement local au processus.
- [ ] Déployer sur un hébergement compatible Nuxt/Nitro après validation des coûts.
- [ ] Configurer l'origine HTTPS, les redirections Auth et tester l'application déployée.

## Priorité 2 : inscription des artisans

L'inscription est bien prévue dans le cahier des charges et le modèle de données,
mais n'est pas encore implémentée. `/devenir-artisan` explique le parcours ;
`POST /api/artisan-applications` renvoie volontairement 503 pour ne pas collecter
des CNI avant que le traitement sécurisé soit prêt.

- [ ] Construire le formulaire complet : nom public, nom légal privé, WhatsApp,
  présentation, expérience, métier principal et métiers secondaires, quartiers couverts.
- [ ] Ajouter CNI recto, CNI verso et selfie privés obligatoires ; justificatif
  professionnel facultatif et photos de réalisations.
- [ ] Contrôler les signatures de fichiers, décodage, dimensions et tailles ;
  retirer les métadonnées EXIF et refuser les formats actifs.
- [ ] Limiter le corps multipart dès l'entrée, les téléversements et leur fréquence.
- [ ] Créer le dossier PENDING, les vérifications et métadonnées de pièces sans
  accepter de statut, badge ou abonnement transmis par le navigateur.
- [ ] Gérer les échecs SQL/Storage avec compensation et nettoyage des fichiers orphelins.
- [ ] Afficher une confirmation et référence sans exposer les documents ni créer
  une autorisation publique de consultation du dossier.
- [ ] Tester les rejets, limites et accès interdits avant activation de la collecte.

## Priorité 3 : dashboard administrateur complet

Le dashboard existe partiellement. Les écrans métier suivants restent à développer :

- [ ] Liste et détail des candidatures, filtres par statut et consultation temporaire
  des justificatifs après MFA, avec journalisation sans URL signée.
- [ ] Demande de complément, approbation/rejet motivé et contrôle du numéro WhatsApp.
- [ ] Contrôle distinct du diplôme et publication explicite des médias approuvés.
- [ ] Suspension, archivage et changement vérifié des coordonnées.
- [ ] File des demandes, détail privé et affectation/réaffectation transactionnelle.
- [ ] Confirmation d'intervention et émission d'invitations `/avis#token=...`.
- [ ] Modération des avis sans réécriture du sens du texte d'origine.
- [ ] Traitement des signalements et décisions motivées, sans suspension automatique.
- [ ] Saisie des paiements confirmés, activation/renouvellement des abonnements et annulation.
- [ ] Édition des offres, horaires, coordonnées du service et fermetures exceptionnelles.
- [ ] Indicateurs métier : couverture, délais, interventions, encaissements et renouvellements.
- [ ] Journalisation transactionnelle des actions sensibles ; l'éditeur de référentiels
  actuel journalise une tentative séparée de la modification.

## Priorité 4 : fiabilité et protection des données

- [ ] Ajouter l'idempotence persistante des demandes et les tests de concurrence.
- [ ] Implémenter la photo de panne privée avec le même traitement sécurisé.
- [ ] Ajouter les tâches de conservation/suppression, suivi des échecs et nettoyage des orphelins.
- [ ] Confirmer les durées de conservation, sauvegardes, récupération des objets et
  réapplication des décisions d'effacement après restauration.
- [ ] Compléter et valider les pages de confidentialité et conditions actuellement
  marquées comme brouillons : exploitant, contacts, pays et prestataires.
- [ ] Mesurer les contacts sans assimiler clics WhatsApp, demandes et interventions.
- [ ] Remplacer la projection bornée à 5 000 lignes par une requête paginée indexée
  avant de dépasser les capacités du pilote.
- [ ] Recette complète avec profils de test synthétiques, aucun vrai justificatif
  d'identité dans les tests ou environnements de prévisualisation.

## Hors MVP

Paiement automatisé, application native, géolocalisation temps réel, messagerie
interne, séquestre et commissions chantier restent reportés.

## Accès et limites

- Tableau de bord Supabase : https://supabase.com/dashboard/project/sxscrsnwajrfepvtpmpl
- Application locale : http://localhost:3000 ; administration : http://localhost:3000/admin
- Aucun mot de passe administrateur n'a encore été créé ni publié.
- Les clés, sessions OAuth, fichiers `.env`, dépendances et fichiers compilés ne
  sont pas destinés au dépôt Git.
