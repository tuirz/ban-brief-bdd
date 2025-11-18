-- Brief BAN - Pipeline minimal mais complet

-- 1. (Re)création propre de l'espace de travail
DROP SCHEMA IF EXISTS ban CASCADE;
CREATE SCHEMA ban;
SET search_path = ban;

-- 2. Table de staging et import CSV
CREATE TABLE adresses_brute (
    id TEXT,
    id_fantoir TEXT,
    numero TEXT,
    rep TEXT,
    nom_voie TEXT,
    code_postal TEXT,
    code_insee TEXT,
    nom_commune TEXT,
    code_insee_ancienne_commune TEXT,
    nom_ancienne_commune TEXT,
    x TEXT,
    y TEXT,
    lon TEXT,
    lat TEXT,
    type_position TEXT,
    alias TEXT,
    nom_ld TEXT,
    libelle_acheminement TEXT,
    nom_afnor TEXT,
    source_position TEXT,
    source_nom_voie TEXT,
    certification_commune TEXT,
    cad_parcelles TEXT
);

COPY adresses_brute
FROM '/docker-entrypoint-initdb.d/Adresses.csv'
DELIMITER ';'
CSV HEADER;

-- 3. Modèle normalisé minimal (commune, code postal, voie, adresse)
CREATE TABLE commune (
    code_insee CHAR(5) PRIMARY KEY,
    nom_commune TEXT NOT NULL,
    code_insee_ancienne_commune CHAR(5),
    nom_ancienne_commune TEXT
);

CREATE TABLE code_postal (
    code_postal CHAR(5) PRIMARY KEY,
    libelle_acheminement TEXT NOT NULL
);

CREATE TABLE commune_code_postal (
    code_insee CHAR(5) REFERENCES commune(code_insee) ON DELETE CASCADE,
    code_postal CHAR(5) REFERENCES code_postal(code_postal) ON DELETE CASCADE,
    PRIMARY KEY (code_insee, code_postal)
);

CREATE TABLE voie (
    id_voie SERIAL PRIMARY KEY,
    code_insee CHAR(5) NOT NULL REFERENCES commune(code_insee),
    nom_voie TEXT NOT NULL,
    id_fantoir VARCHAR(20),
    nom_afnor TEXT,
    source_nom_voie TEXT,
    UNIQUE (code_insee, nom_voie)
);

CREATE TABLE lieu_dit (
    id_lieu_dit SERIAL PRIMARY KEY,
    nom_ld TEXT UNIQUE
);

CREATE TABLE cad_parcelle (
    id_cad_parcelle SERIAL PRIMARY KEY,
    cad_parcelles TEXT UNIQUE
);

CREATE TABLE adresse (
    id_adresse SERIAL PRIMARY KEY,
    id_ban TEXT UNIQUE NOT NULL,
    numero INTEGER,
    rep VARCHAR(10),
    lon NUMERIC(11,7),
    lat NUMERIC(11,7),
    x NUMERIC(12,2),
    y NUMERIC(12,2),
    type_position VARCHAR(50),
    alias TEXT,
    source_position VARCHAR(50),
    certification_commune VARCHAR(10),
    cadastre_reference TEXT,
    date_creation TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    date_maj TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    code_insee CHAR(5) NOT NULL REFERENCES commune(code_insee),
    code_postal CHAR(5) NOT NULL,
    id_voie INTEGER NOT NULL REFERENCES voie(id_voie),
    id_lieu_dit INTEGER REFERENCES lieu_dit(id_lieu_dit),
    id_cad_parcelle INTEGER REFERENCES cad_parcelle(id_cad_parcelle),
    CONSTRAINT fk_commune_cp FOREIGN KEY (code_insee, code_postal)
        REFERENCES commune_code_postal(code_insee, code_postal)
);

-- 4. Insertion avec nettoyage rapide
WITH cleaned_communes AS (
    SELECT DISTINCT
        LPAD(TRIM(code_insee), 5, '0') AS code_insee,
        NULLIF(TRIM(nom_commune), '') AS nom_commune,
        NULLIF(TRIM(code_insee_ancienne_commune), '') AS code_insee_ancienne_commune,
        NULLIF(TRIM(nom_ancienne_commune), '') AS nom_ancienne_commune
    FROM adresses_brute
)
INSERT INTO commune
SELECT * FROM cleaned_communes
WHERE code_insee IS NOT NULL AND nom_commune IS NOT NULL
ON CONFLICT (code_insee) DO UPDATE
SET nom_commune = EXCLUDED.nom_commune,
    code_insee_ancienne_commune = EXCLUDED.code_insee_ancienne_commune,
    nom_ancienne_commune = EXCLUDED.nom_ancienne_commune;

WITH cleaned_cp AS (
    SELECT DISTINCT
        CASE
            WHEN TRIM(code_postal) ~ '^\d{5}$' THEN TRIM(code_postal)
            WHEN TRIM(code_postal) ~ '^\d{1,4}$' THEN LPAD(TRIM(code_postal), 5, '0')
            ELSE NULL
        END AS code_postal,
        COALESCE(NULLIF(TRIM(libelle_acheminement), ''), 'Non renseigné') AS libelle_acheminement
    FROM adresses_brute
)
INSERT INTO code_postal
SELECT * FROM cleaned_cp
WHERE code_postal IS NOT NULL
ON CONFLICT (code_postal) DO UPDATE
SET libelle_acheminement = EXCLUDED.libelle_acheminement;

INSERT INTO commune_code_postal
SELECT DISTINCT
    LPAD(TRIM(code_insee), 5, '0'),
    CASE
        WHEN TRIM(code_postal) ~ '^\d{5}$' THEN TRIM(code_postal)
        WHEN TRIM(code_postal) ~ '^\d{1,4}$' THEN LPAD(TRIM(code_postal), 5, '0')
        ELSE NULL
    END
FROM adresses_brute
WHERE code_insee IS NOT NULL AND code_postal IS NOT NULL
ON CONFLICT DO NOTHING;

INSERT INTO lieu_dit (nom_ld)
SELECT DISTINCT NULLIF(TRIM(nom_ld), '')
FROM adresses_brute
WHERE NULLIF(TRIM(nom_ld), '') IS NOT NULL
ON CONFLICT DO NOTHING;

INSERT INTO cad_parcelle (cad_parcelles)
SELECT DISTINCT NULLIF(TRIM(cad_parcelles), '')
FROM adresses_brute
WHERE NULLIF(TRIM(cad_parcelles), '') IS NOT NULL
ON CONFLICT DO NOTHING;

WITH cleaned_voies AS (
    SELECT DISTINCT
        LPAD(TRIM(code_insee), 5, '0') AS code_insee,
        NULLIF(TRIM(nom_voie), '') AS nom_voie,
        NULLIF(TRIM(id_fantoir), '') AS id_fantoir,
        NULLIF(TRIM(nom_afnor), '') AS nom_afnor,
        NULLIF(TRIM(source_nom_voie), '') AS source_nom_voie
    FROM adresses_brute
)
INSERT INTO voie (code_insee, nom_voie, id_fantoir, nom_afnor, source_nom_voie)
SELECT * FROM cleaned_voies
WHERE code_insee IS NOT NULL AND nom_voie IS NOT NULL
ON CONFLICT (code_insee, nom_voie) DO UPDATE
SET id_fantoir = COALESCE(EXCLUDED.id_fantoir, voie.id_fantoir),
    nom_afnor = COALESCE(EXCLUDED.nom_afnor, voie.nom_afnor),
    source_nom_voie = COALESCE(EXCLUDED.source_nom_voie, voie.source_nom_voie);

WITH cleaned_adresses AS (
    SELECT
        id,
        LPAD(TRIM(code_insee), 5, '0') AS code_insee,
        CASE
            WHEN TRIM(code_postal) ~ '^\d{5}$' THEN TRIM(code_postal)
            WHEN TRIM(code_postal) ~ '^\d{1,4}$' THEN LPAD(TRIM(code_postal), 5, '0')
            ELSE NULL
        END AS code_postal,
        NULLIF(TRIM(nom_voie), '') AS nom_voie,
        NULLIF(TRIM(id_fantoir), '') AS id_fantoir,
        NULLIF(TRIM(numero), '')::INTEGER AS numero,
        NULLIF(TRIM(rep), '') AS rep,
        NULLIF(TRIM(lon), '')::NUMERIC(11,7) AS lon,
        NULLIF(TRIM(lat), '')::NUMERIC(11,7) AS lat,
        NULLIF(TRIM(x), '')::NUMERIC(12,2) AS x,
        NULLIF(TRIM(y), '')::NUMERIC(12,2) AS y,
        NULLIF(TRIM(type_position), '') AS type_position,
        NULLIF(TRIM(source_position), '') AS source_position,
        NULLIF(TRIM(alias), '') AS alias,
        NULLIF(TRIM(certification_commune), '') AS certification_commune,
        NULLIF(TRIM(nom_ld), '') AS nom_ld,
        NULLIF(TRIM(cad_parcelles), '') AS cad_parcelles
    FROM adresses_brute
)
INSERT INTO adresse (
    id_ban, numero, rep,
    lon, lat, x, y,
    type_position, source_position, alias, certification_commune,
    cadastre_reference, code_insee, code_postal,
    id_voie, id_lieu_dit, id_cad_parcelle
)
SELECT
    c.id,
    c.numero,
    c.rep,
    c.lon,
    c.lat,
    c.x,
    c.y,
    c.type_position,
    c.source_position,
    c.alias,
    c.certification_commune,
    c.cad_parcelles,
    c.code_insee,
    c.code_postal,
    v.id_voie,
    ld.id_lieu_dit,
    cp.id_cad_parcelle
FROM cleaned_adresses c
JOIN voie v
  ON v.code_insee = c.code_insee AND v.nom_voie = c.nom_voie
LEFT JOIN lieu_dit ld ON ld.nom_ld = c.nom_ld
LEFT JOIN cad_parcelle cp ON cp.cad_parcelles = c.cad_parcelles
WHERE c.code_insee IS NOT NULL AND c.code_postal IS NOT NULL AND c.nom_voie IS NOT NULL
ON CONFLICT (id_ban) DO NOTHING;

-- 5. Index essentiels
CREATE INDEX IF NOT EXISTS idx_commune_nom ON commune(nom_commune);
CREATE INDEX IF NOT EXISTS idx_adresse_commune_voie ON adresse(code_insee, id_voie);
CREATE INDEX IF NOT EXISTS idx_adresse_code_postal ON adresse(code_postal);
CREATE INDEX IF NOT EXISTS idx_adresse_coords ON adresse(lon, lat);

-- 6. Procédure et triggers
CREATE OR REPLACE PROCEDURE upsert_adresse(
    p_id_ban TEXT,
    p_numero INTEGER,
    p_rep TEXT,
    p_nom_voie TEXT,
    p_code_insee CHAR(5),
    p_code_postal CHAR(5),
    p_nom_commune TEXT,
    p_libelle_acheminement TEXT,
    p_lon NUMERIC,
    p_lat NUMERIC,
    p_type_position TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_id_voie INTEGER;
BEGIN
    IF p_code_postal IS NULL OR p_code_postal !~ '^\d{5}$' THEN
        RAISE EXCEPTION 'Code postal invalide pour %', p_id_ban;
    END IF;

    INSERT INTO commune(code_insee, nom_commune)
    VALUES (p_code_insee, p_nom_commune)
    ON CONFLICT (code_insee) DO UPDATE
    SET nom_commune = EXCLUDED.nom_commune;

    INSERT INTO code_postal(code_postal, libelle_acheminement)
    VALUES (p_code_postal, COALESCE(p_libelle_acheminement, 'Non renseigné'))
    ON CONFLICT (code_postal) DO UPDATE
    SET libelle_acheminement = EXCLUDED.libelle_acheminement;

    INSERT INTO commune_code_postal(code_insee, code_postal)
    VALUES (p_code_insee, p_code_postal)
    ON CONFLICT DO NOTHING;

    INSERT INTO voie(code_insee, nom_voie)
    VALUES (p_code_insee, p_nom_voie)
    ON CONFLICT (code_insee, nom_voie) DO NOTHING
    RETURNING id_voie INTO v_id_voie;

    IF v_id_voie IS NULL THEN
        SELECT id_voie INTO v_id_voie FROM voie WHERE code_insee = p_code_insee AND nom_voie = p_nom_voie;
    END IF;

    INSERT INTO adresse(id_ban, numero, rep, lon, lat, type_position, code_insee, code_postal, id_voie)
    VALUES (p_id_ban, p_numero, p_rep, p_lon, p_lat, p_type_position, p_code_insee, p_code_postal, v_id_voie)
    ON CONFLICT (id_ban) DO UPDATE
    SET numero = EXCLUDED.numero,
        rep = EXCLUDED.rep,
        lon = EXCLUDED.lon,
        lat = EXCLUDED.lat,
        type_position = EXCLUDED.type_position,
        code_insee = EXCLUDED.code_insee,
        code_postal = EXCLUDED.code_postal,
        id_voie = EXCLUDED.id_voie;
END;
$$;

CREATE OR REPLACE FUNCTION verify_adresse_quality()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.lat IS NOT NULL AND (NEW.lat < -90 OR NEW.lat > 90) THEN
        RAISE EXCEPTION 'Latitude invalide pour %', NEW.id_ban;
    END IF;
    IF NEW.lon IS NOT NULL AND (NEW.lon < -180 OR NEW.lon > 180) THEN
        RAISE EXCEPTION 'Longitude invalide pour %', NEW.id_ban;
    END IF;
    IF NEW.code_postal IS NULL OR NEW.code_postal !~ '^\d{5}$' THEN
        RAISE EXCEPTION 'Code postal invalide pour %', NEW.id_ban;
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION refresh_date_maj()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.date_maj = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_adresse_quality
BEFORE INSERT OR UPDATE ON adresse
FOR EACH ROW EXECUTE FUNCTION verify_adresse_quality();

CREATE TRIGGER trg_adresse_date_maj
BEFORE UPDATE ON adresse
FOR EACH ROW EXECUTE FUNCTION refresh_date_maj();

-- 7. Vues et procédures utilitaires correspondant aux requêtes demandées
CREATE OR REPLACE VIEW v_adresses_detail AS
SELECT a.id_ban, a.numero, a.rep, v.nom_voie, c.nom_commune, a.code_postal, a.lon, a.lat
FROM adresse a
JOIN voie v ON v.id_voie = a.id_voie
JOIN commune c ON c.code_insee = a.code_insee;

CREATE OR REPLACE VIEW v_adresses_par_commune AS
SELECT c.nom_commune, v.nom_voie, COUNT(a.id_adresse) AS nb_adresses
FROM commune c
JOIN voie v ON v.code_insee = c.code_insee
LEFT JOIN adresse a ON a.id_voie = v.id_voie
GROUP BY c.nom_commune, v.nom_voie;

CREATE OR REPLACE VIEW v_communes_distinctes AS
SELECT nom_commune FROM commune ORDER BY nom_commune;

CREATE OR REPLACE VIEW v_adresses_sans_cp AS
SELECT a.id_ban, c.nom_commune
FROM adresse a JOIN commune c ON c.code_insee = a.code_insee
WHERE a.code_postal IS NULL;

CREATE OR REPLACE PROCEDURE renommer_voie(p_id_voie INT, p_nouveau_nom TEXT)
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE voie SET nom_voie = p_nouveau_nom WHERE id_voie = p_id_voie;
END;
$$;

CREATE OR REPLACE PROCEDURE supprimer_adresses_sans_numero()
LANGUAGE plpgsql
AS $$
BEGIN
    DELETE FROM adresse WHERE numero IS NULL;
END;
$$;

CREATE OR REPLACE VIEW v_doublons_adresse AS
SELECT numero, id_voie, code_postal, code_insee, COUNT(*) AS occurrences
FROM adresse
GROUP BY numero, id_voie, code_postal, code_insee
HAVING COUNT(*) > 1;

CREATE OR REPLACE VIEW v_adresses_sans_coordonnees AS
SELECT id_ban FROM adresse WHERE lon IS NULL OR lat IS NULL;

CREATE OR REPLACE VIEW v_code_postal_volumineux AS
SELECT code_postal, COUNT(*) AS nb_adresses
FROM adresse
GROUP BY code_postal
HAVING COUNT(*) > 10000;

CREATE OR REPLACE VIEW v_moyenne_par_commune AS
SELECT AVG(nb) AS moyenne_par_commune
FROM (SELECT COUNT(*) AS nb FROM adresse GROUP BY code_insee) s;

CREATE OR REPLACE VIEW v_top10_communes AS
SELECT c.nom_commune, COUNT(*) AS nb
FROM commune c JOIN adresse a ON a.code_insee = c.code_insee
GROUP BY c.nom_commune
ORDER BY nb DESC
LIMIT 10;

CREATE OR REPLACE VIEW v_completude_adresse AS
SELECT
    SUM(CASE WHEN numero IS NOT NULL THEN 1 ELSE 0 END) * 100.0 / COUNT(*) AS pct_numero,
    SUM(CASE WHEN id_voie IS NOT NULL THEN 1 ELSE 0 END) * 100.0 / COUNT(*) AS pct_voie,
    SUM(CASE WHEN code_postal IS NOT NULL THEN 1 ELSE 0 END) * 100.0 / COUNT(*) AS pct_cp,
    SUM(CASE WHEN code_insee IS NOT NULL THEN 1 ELSE 0 END) * 100.0 / COUNT(*) AS pct_commune
FROM adresse;
