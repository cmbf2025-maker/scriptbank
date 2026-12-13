-- ============================================================
-- SCRIPTBILL RLS RULES (review N8, N15)
-- Run after schema.sql or scriptbill_migration.sql. Safe to run more than once.
--
-- Deletion stays with the network: any node can delete a block it rejects, locally and on the servers,
-- and honest nodes and witnesses reshare blocks that were deleted wrongly. These rules only make sure:
--   * created_at is stamped by the server on insert, so clients can't backdate it. scriptbill.js uses it
--     for the 2.1.0 upgrade cut-off (#UPGRADE_CUTOFF) and the settlement check.
--   * a stored block can't be rewritten in place. An update may only change "data" (peer connection info)
--     and add witnesses. A rewritten row couldn't be repaired by a reshare (the blockID already exists),
--     while a deleted one can simply be inserted again.
-- ============================================================
BEGIN;

-- -- server-side created_at --
CREATE OR REPLACE FUNCTION public.sb_force_created_at() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    NEW.created_at := NOW();
    RETURN NEW;
END;
$$;

DO $$
DECLARE t TEXT;
BEGIN
    FOREACH t IN ARRAY ARRAY['blocks','exchange_notes','budgets','products','adverts','agreements','notes'] LOOP
        EXECUTE format('DROP TRIGGER IF EXISTS trg_%s_created_at ON public.%I', t, t);
        EXECUTE format('CREATE TRIGGER trg_%s_created_at BEFORE INSERT ON public.%I FOR EACH ROW EXECUTE FUNCTION public.sb_force_created_at()', t, t);
    END LOOP;
END $$;

-- -- blocks: content is immutable once stored --
CREATE OR REPLACE FUNCTION public.sb_blocks_guard_update() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    merged   JSONB := OLD.raw;
    new_data JSONB := NEW.data;
BEGIN
    IF NEW.raw ? 'data' THEN
        merged := jsonb_set(merged, '{data}', NEW.raw->'data', true);
    END IF;
    -- witnesses can be added, never removed
    IF COALESCE(NEW.raw->'witnesses', '[]'::JSONB) @> COALESCE(OLD.raw->'witnesses', '[]'::JSONB) THEN
        merged := jsonb_set(merged, '{witnesses}', COALESCE(NEW.raw->'witnesses', '[]'::JSONB), true);
    END IF;
    NEW := OLD;
    NEW.raw        := merged;
    NEW.data       := new_data;
    NEW.updated_at := NOW();
    RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_blocks_guard_update ON public.blocks;
CREATE TRIGGER trg_blocks_guard_update BEFORE UPDATE ON public.blocks
    FOR EACH ROW EXECUTE FUNCTION public.sb_blocks_guard_update();

-- -- remove the earlier server-side quorum delete, if it was installed --
DROP TRIGGER IF EXISTS trg_blocks_guard_insert ON public.blocks;
DROP FUNCTION IF EXISTS public.sb_blocks_guard_insert();
DROP TABLE IF EXISTS public.rejections, public.rejected_blocks;

-- -- row level security --
DROP POLICY IF EXISTS "blocks_all"         ON public.blocks;
DROP POLICY IF EXISTS "exchange_notes_all" ON public.exchange_notes;
DROP POLICY IF EXISTS "budgets_all"        ON public.budgets;
DROP POLICY IF EXISTS "products_all"       ON public.products;
DROP POLICY IF EXISTS "adverts_all"        ON public.adverts;
DROP POLICY IF EXISTS "agreements_all"     ON public.agreements;
DROP POLICY IF EXISTS "notes_all"          ON public.notes;

DO $$
DECLARE t TEXT;
BEGIN
    FOREACH t IN ARRAY ARRAY['blocks','exchange_notes','budgets','products','adverts','agreements','notes'] LOOP
        EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', t || '_select', t);
        EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', t || '_insert', t);
        EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', t || '_update', t);
        EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', t || '_delete', t);
        EXECUTE format('CREATE POLICY %I ON public.%I FOR SELECT USING (true)', t || '_select', t);
        EXECUTE format('CREATE POLICY %I ON public.%I FOR INSERT WITH CHECK (true)', t || '_insert', t);
    END LOOP;
    -- nodes delete rejected blocks and their rows (blocks updates are limited by the trigger above).
    -- notes are left out: a stored note can't be overwritten or deleted through the public key.
    FOREACH t IN ARRAY ARRAY['blocks','exchange_notes','budgets','products','adverts','agreements'] LOOP
        EXECUTE format('CREATE POLICY %I ON public.%I FOR UPDATE USING (true) WITH CHECK (true)', t || '_update', t);
        EXECUTE format('CREATE POLICY %I ON public.%I FOR DELETE USING (true)', t || '_delete', t);
    END LOOP;
END $$;

GRANT DELETE ON public.blocks, public.exchange_notes, public.budgets, public.products,
                public.adverts, public.agreements TO anon, authenticated;

COMMIT;