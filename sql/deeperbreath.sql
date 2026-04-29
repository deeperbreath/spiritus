                
CREATE TABLE chemicals (
    id                  BIGSERIAL PRIMARY KEY,
    preferred_name      TEXT NOT NULL,
    cas_number          TEXT,
    ec_number           TEXT,
    molecular_formula   TEXT,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),

 
    CONSTRAINT chemicals_preferred_name_not_blank
        CHECK (btrim(preferred_name) <> ''),

    CONSTRAINT chemicals_cas_number_not_blank
        CHECK (cas_number IS NULL OR btrim(cas_number) <> ''),

    CONSTRAINT chemicals_ec_number_not_blank
        CHECK (ec_number IS NULL OR btrim(ec_number) <> '')
);

CREATE TABLE chemical_synonyms (
    id              BIGSERIAL PRIMARY KEY,
    chemical_id     BIGINT NOT NULL REFERENCES chemicals(id) ON DELETE CASCADE,
    synonym         TEXT NOT NULL,
    synonym_type    synonym_type_enum NOT NULL,
    
    CONSTRAINT chemical_synonyms_synonym_not_blank
        CHECK (btrim(synonym) <> '')
);

CREATE TABLE IF NOT EXISTS agencies (
    id              BIGSERIAL PRIMARY KEY,
    name            TEXT NOT NULL,
    country         TEXT,
    standard_name   TEXT NOT NULL,

    CONSTRAINT agencies_name_not_blank
        CHECK (btrim(name) <> ''),

    CONSTRAINT agencies_standard_name_not_blank
        CHECK (btrim(standard_name) <> '')
);

CREATE TABLE IF NOT EXISTS source_documents (
    id                  BIGSERIAL PRIMARY KEY,
    title               TEXT NOT NULL,
    publisher           TEXT,
    version             TEXT,
    publication_date    DATE,
    url                 TEXT,
    checksum            TEXT,

    CONSTRAINT source_documents_title_not_blank
        CHECK (btrim(title) <> '')
);

CREATE TABLE IF NOT EXISTS exposure_limits (
    id                          BIGSERIAL PRIMARY KEY,
    chemical_id                 BIGINT NOT NULL REFERENCES chemicals(id) ON DELETE CASCADE,
    agency_id                   BIGINT NOT NULL REFERENCES agencies(id) ON DELETE RESTRICT,
    limit_type                  limit_type_enum NOT NULL,
    value                       NUMERIC(18,6) NOT NULL,
    unit                        unit_enum NOT NULL,
    averaging_period_minutes    INTEGER,
    skin_flag                   BOOLEAN NOT NULL DEFAULT FALSE,
    notation                    TEXT,
    carcinogen_flag             BOOLEAN NOT NULL DEFAULT FALSE,
    basis_note                  TEXT,
    source_document_id          BIGINT REFERENCES source_documents(id) ON DELETE SET NULL,
    effective_date              DATE,
    retired_date                DATE,
    is_current                  BOOLEAN NOT NULL DEFAULT TRUE,
    review_status               review_status_enum NOT NULL DEFAULT 'draft',

    CONSTRAINT exposure_limits_value_positive
        CHECK (value >= 0),

    CONSTRAINT exposure_limits_averaging_period_positive
        CHECK (averaging_period_minutes IS NULL OR averaging_period_minutes > 0),

    CONSTRAINT exposure_limits_dates_valid
        CHECK (
            retired_date IS NULL
            OR effective_date IS NULL
            OR retired_date >= effective_date
        )
);

CREATE TABLE IF NOT EXISTS chemical_identifiers (
    id                  BIGSERIAL PRIMARY KEY,
    chemical_id         BIGINT NOT NULL REFERENCES chemicals(id) ON DELETE CASCADE,
    identifier_type     identifier_type_enum NOT NULL,
    identifier_value    TEXT NOT NULL,

    CONSTRAINT chemical_identifiers_value_not_blank
        CHECK (btrim(identifier_value) <> '')
);

-- =========================================================
-- UNIQUE CONSTRAINTS
-- =========================================================

-- CAS and EC are unique when present
CREATE UNIQUE INDEX IF NOT EXISTS ux_chemicals_cas_number
    ON chemicals (cas_number)
    WHERE cas_number IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS ux_chemicals_ec_number
    ON chemicals (ec_number)
    WHERE ec_number IS NOT NULL;

-- Avoid duplicate synonyms of same type for same chemical
CREATE UNIQUE INDEX IF NOT EXISTS ux_chemical_synonyms_unique
    ON chemical_synonyms (chemical_id, lower(synonym), synonym_type);

-- Avoid duplicate agencies by normalized combination
CREATE UNIQUE INDEX IF NOT EXISTS ux_agencies_unique
    ON agencies (lower(name), lower(coalesce(country, '')), lower(standard_name));

-- Avoid duplicate identifier records
CREATE UNIQUE INDEX IF NOT EXISTS ux_chemical_identifiers_unique
    ON chemical_identifiers (chemical_id, identifier_type, identifier_value);

-- Optional checksum uniqueness when present
CREATE UNIQUE INDEX IF NOT EXISTS ux_source_documents_checksum
    ON source_documents (checksum)
    WHERE checksum IS NOT NULL;

-- Prevent exact duplicate exposure rows for same active source combination
CREATE UNIQUE INDEX IF NOT EXISTS ux_exposure_limits_unique
    ON exposure_limits (
        chemical_id,
        agency_id,
        limit_type,
        unit,
        coalesce(averaging_period_minutes, -1),
        coalesce(source_document_id, -1),
        coalesce(effective_date, DATE '1900-01-01')
    );

-- =========================================================
-- PERFORMANCE INDEXES
-- =========================================================

CREATE INDEX IF NOT EXISTS ix_chemicals_preferred_name
    ON chemicals (lower(preferred_name));

CREATE INDEX IF NOT EXISTS ix_chemical_synonyms_synonym
    ON chemical_synonyms (lower(synonym));

CREATE INDEX IF NOT EXISTS ix_exposure_limits_chemical_id
    ON exposure_limits (chemical_id);

CREATE INDEX IF NOT EXISTS ix_exposure_limits_agency_id
    ON exposure_limits (agency_id);

CREATE INDEX IF NOT EXISTS ix_exposure_limits_limit_type
    ON exposure_limits (limit_type);

CREATE INDEX IF NOT EXISTS ix_exposure_limits_is_current
    ON exposure_limits (is_current);

CREATE INDEX IF NOT EXISTS ix_exposure_limits_current_lookup
    ON exposure_limits (chemical_id, agency_id, limit_type, is_current);

CREATE INDEX IF NOT EXISTS ix_chemical_identifiers_lookup
    ON chemical_identifiers (identifier_type, identifier_value);

-- =========================================================
-- TRIGGERS
-- =========================================================

DROP TRIGGER IF EXISTS trg_chemicals_set_updated_at ON chemicals;

CREATE TRIGGER trg_chemicals_set_updated_at
BEFORE UPDATE ON chemicals
FOR EACH ROW
EXECUTE FUNCTION set_updated_at();

