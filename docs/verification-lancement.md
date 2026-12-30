# Vérification du socle de lancement

## Périmètre

Le socle comprend l'annuaire, les formulaires texte, les avis sur invitation,
l'authentification administrative avec MFA, les référentiels configurables et les
migrations de base. La collecte documentaire et plusieurs parcours de gestion
restent désactivés ou non implémentés ; consulter `api-implementation.md`.

## Contrôles locaux

- `npm.cmd test` : 58 tests unitaires réussis, dont quatre sur la confidentialité des liens d'avis.
- `npm.cmd run typecheck` : réussi après correction du typage de la projection annuaire.
- `npm.cmd run build` : compilation de production réussie.
- Vitest mis à jour de la version 3 à la version 5.1.2 ; les tests restent passants.
- `package-lock.json` ajouté pour permettre une installation reproductible avec `npm.cmd ci`.

Les tests unitaires utilisent des doublures pour Auth et la base ; ils ne
constituent pas une validation d'un projet Supabase distant.

## Dépendances

L'audit après mise à jour ne signale plus de vulnérabilité critique. Il reste
dix alertes dans l'arbre de dépendances : neuf modérées et une élevée, notamment
sur des dépendances transitives de Nuxt/Nitro et de ses outils de construction.
Elles restent à qualifier et corriger avant exposition publique. Aucune
rétrogradation du framework ni substitution majeure forcée de dépendance
transitive n'a été appliquée pour masquer ces alertes.

Une compilation réussie et un audit sans alerte critique ne constituent pas une
certification de sécurité. Le résultat de `npm.cmd audit` est daté et doit être
réexécuté avant livraison.

## Accès distant

La connexion Supabase MCP est configurée pour une authentification OAuth.
L'autorisation OAuth a été obtenue. Après accord explicite pour un coût de
0 $/mois, le projet `sxscrsnwajrfepvtpmpl` a été créé sur le plan gratuit en
`eu-west-1`. Les trois migrations et les référentiels initiaux ont été appliqués.
Les 22 tables métier ont la RLS active et aucun droit direct pour `anon` ou
`authenticated` n'a été observé sur ces tables ou les RPC publiques.

Les métadonnées distantes signalent cependant encore des droits effectifs sur
les tables Storage pour ces rôles ; leur origine et leur effet, avec les politiques
RLS, doivent être vérifiés par des tests d'accès avant collecte documentaire.
Il n'existe pas encore d'utilisateur administrateur créé pour l'application ni
de connexion applicative configurée. La collecte de CNI reste fermée.
Consulter `../RESTE_A_FAIRE.md` pour le suivi complet.
