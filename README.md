# Brief BAN bdd

## Éléments
- `docker-compose.yml` : Postgres 18 exposé sur `localhost:5433`, monte `./init` et le volume persistant.
- `init/Adresses.csv` : fichier BAN fourni (département 98754).
- `init/init.sql` : supprime/recrée le schéma `ban`, charge le CSV dans `adresses_brute`, normalise, ajoute index + procédure + triggers + vues. Les tables/contraintes implémentent exactement le MPD de `MERISE.drawio` (commune ↔ voie ↔ adresse, code postal, unicité `id_ban`, cohérence commune/code postal, validations GPS/dates). Les attributs optionnels `nom_ld` et `cad_parcelles` sont conservés en colonnes et aussi normalisés via les tables `lieu_dit` et `cad_parcelle` pour faciliter les jointures et éviter les duplications.
- `MERISE.drawio` : MCD/MLD/MPD + règles et dictionnaire.

## Démarrage
```bash
docker compose up -d      # crée la base brief_bdd et exécute init.sql
```
Connexion (psql, DBeaver…) :
```
hôte 127.0.0.1
port 5433
base brief_bdd
user postgres
pass postgres
```

### Recharger le CSV
```bash
docker compose down -v    # supprime la base
docker compose up -d
```

## Vérifications rapides
```sql
SELECT COUNT(*) FROM ban.adresses_brute;
SELECT COUNT(*) FROM ban.adresse;
SELECT * FROM ban.v_adresses_detail LIMIT 10;
SELECT * FROM ban.v_top10_communes;
SELECT * FROM ban.v_doublons_adresse;
```

## Livrables couverts
- MERISE + dictionnaire/règles (`MERISE.drawio`).
- Script SQL complet (`init/init.sql`).
- Docker Compose prêt à l’emploi.
- README succinct expliquant installation, connexion et tests.
