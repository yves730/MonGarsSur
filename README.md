# MonGarsSur

Plateforme de mise en relation avec des artisans au Cameroun, construite avec
Nuxt, Vue 3, TypeScript, Nitro et Supabase.

## Documentation

La documentation du projet est rédigée en français. Les noms techniques de tables,
routes, variables et commandes sont conservés tels qu'ils apparaissent dans le code.

- [Contrat de l'API](docs/api-contract.md)
- [Implémentation de l'API et limites actuelles](docs/api-implementation.md)
- [Installation Supabase, sécurité et vérifications](docs/supabase.md)
- [Interface, authentification et limites d'intégration](app/FRONTEND.md)
- [Reste à faire, dashboard admin et inscription artisan](RESTE_A_FAIRE.md)

## État du projet

Le dépôt contient un socle applicatif et des migrations versionnées. Cela ne
constitue pas un MVP complet ni un service déployé. La configuration du projet
Supabase distant et les vérifications d'intégration restent nécessaires.
La collecte de pièces d'identité est désactivée tant que le traitement sécurisé
des fichiers n'est pas disponible.

Ne jamais enregistrer les clés privilégiées, mots de passe ou pièces d'identité
réelles dans le dépôt. Consulter `.env.example` pour les noms des paramètres.

## Lancement local

Prérequis : Node.js 22.12 ou supérieur et npm. Sous Windows PowerShell, utiliser
`npm.cmd` si l'exécution de `npm.ps1` est bloquée.

```powershell
npm.cmd ci
npm.cmd test
npm.cmd run typecheck
npm.cmd run build
npm.cmd run start:local
```

Le serveur local écoute sur `http://localhost:3000`, uniquement sur cette machine.
Le fichier `.env`, s'il existe, est chargé sans afficher ses valeurs. Sans
configuration Supabase, les pages présentent un état indisponible explicite et
les écritures ne sont pas simulées. La route `/api/health` indique seulement la
présence de configuration, pas la disponibilité réelle de la base.

## Connexion Supabase à OpenCode

La connexion MCP du projet est définie dans `.opencode/opencode.json`, sans clé
ni mot de passe. Depuis le répertoire du projet :

```powershell
opencode.cmd mcp auth supabase
opencode.cmd mcp auth list
```

L'authentification ouvre le navigateur pour autoriser l'organisation Supabase.
Quitter puis redémarrer OpenCode depuis ce projet pour charger les nouveaux
outils. Après création du projet dédié, restreindre la connexion à son
`project_ref`. Aucune ressource payante n'est créée sans accord explicite.
