-- ============================================================
-- SCRIPTBILL MIGRATION: brings an existing server to the new schema without losing blocks.
-- Safe to run more than once.
-- ============================================================
BEGIN;

CREATE OR REPLACE FUNCTION public.sb_num(t TEXT) RETURNS NUMERIC
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE WHEN t ~ '^[[:space:]]*-?[0-9]+([.][0-9]+)?([eE][-+]?[0-9]+)?[[:space:]]*$' THEN t::NUMERIC ELSE NULL END
$$;

-- ── blocks ──
-- two notes can transact in the same millisecond
ALTER TABLE public.blocks DROP CONSTRAINT IF EXISTS "blocks_transTime_key";

-- every row keeps the whole block in raw
UPDATE public.blocks b SET raw = to_jsonb(b) - 'id' - 'created_at' - 'updated_at' WHERE raw IS NULL;
ALTER TABLE public.blocks ALTER COLUMN raw SET NOT NULL;

-- every block carries an exchange note
UPDATE public.blocks SET "exchangeNote" = COALESCE(raw->'exchangeNote', '{}'::JSONB) WHERE "exchangeNote" IS NULL;
ALTER TABLE public.blocks ALTER COLUMN "exchangeNote" SET DEFAULT '{}'::JSONB;
ALTER TABLE public.blocks ALTER COLUMN "exchangeNote" SET NOT NULL;
ALTER TABLE public.blocks ALTER COLUMN "blockID" SET NOT NULL;
ALTER TABLE public.blocks ALTER COLUMN "transType" SET NOT NULL;
ALTER TABLE public.blocks ADD COLUMN IF NOT EXISTS "nextWalletHASH" TEXT UNIQUE;

-- the loan columns were plain columns written by saveBlock; they're now read from raw
ALTER TABLE public.blocks
    DROP COLUMN IF EXISTS "loanWallet",     DROP COLUMN IF EXISTS "loanSign",
    DROP COLUMN IF EXISTS "loanPrev",       DROP COLUMN IF EXISTS "loanSeq",
    DROP COLUMN IF EXISTS "walletLoan",     DROP COLUMN IF EXISTS "walletBorrowed",
    DROP COLUMN IF EXISTS "walletRepaid",   DROP COLUMN IF EXISTS "walletLate",
    DROP COLUMN IF EXISTS "principalPaid";

ALTER TABLE public.blocks
    ADD COLUMN IF NOT EXISTS "productNote"    JSONB   GENERATED ALWAYS AS (raw->'productNote') STORED,
    ADD COLUMN IF NOT EXISTS "chainTag"       TEXT    GENERATED ALWAYS AS (raw->>'chainTag') STORED,
    ADD COLUMN IF NOT EXISTS "rankCode"       TEXT    GENERATED ALWAYS AS (raw->>'rankCode') STORED,
    ADD COLUMN IF NOT EXISTS "splitOf"        TEXT    GENERATED ALWAYS AS (raw->>'splitOf') STORED,
    ADD COLUMN IF NOT EXISTS "profitKey"      TEXT    GENERATED ALWAYS AS (raw->>'profitKey') STORED,
    ADD COLUMN IF NOT EXISTS "shareOf"        TEXT    GENERATED ALWAYS AS (raw->>'shareOf') STORED,
    ADD COLUMN IF NOT EXISTS "profitOrigin"   TEXT    GENERATED ALWAYS AS (raw->>'profitOrigin') STORED,
    ADD COLUMN IF NOT EXISTS "itemOf"         TEXT    GENERATED ALWAYS AS (raw->>'itemOf') STORED,
    ADD COLUMN IF NOT EXISTS "publicChain"    TEXT    GENERATED ALWAYS AS (raw->>'publicChain') STORED,
    ADD COLUMN IF NOT EXISTS "nextRecipient"  TEXT    GENERATED ALWAYS AS (raw->>'nextRecipient') STORED,
    ADD COLUMN IF NOT EXISTS "saleOf"         TEXT    GENERATED ALWAYS AS (raw->>'saleOf') STORED,
    ADD COLUMN IF NOT EXISTS "saleValue"      NUMERIC GENERATED ALWAYS AS (public.sb_num(raw->>'saleValue')) STORED,
    ADD COLUMN IF NOT EXISTS "taxOf"          TEXT    GENERATED ALWAYS AS (raw->>'taxOf') STORED,
    ADD COLUMN IF NOT EXISTS "sellOf"         TEXT    GENERATED ALWAYS AS (raw->>'sellOf') STORED,
    ADD COLUMN IF NOT EXISTS "bondType"       TEXT    GENERATED ALWAYS AS (raw->>'bondType') STORED,
    ADD COLUMN IF NOT EXISTS "loanWallet"     TEXT    GENERATED ALWAYS AS (raw->>'loanWallet') STORED,
    ADD COLUMN IF NOT EXISTS "loanSign"       TEXT    GENERATED ALWAYS AS (raw->>'loanSign') STORED,
    ADD COLUMN IF NOT EXISTS "loanPrev"       TEXT    GENERATED ALWAYS AS (raw->>'loanPrev') STORED,
    ADD COLUMN IF NOT EXISTS "loanSeq"        NUMERIC GENERATED ALWAYS AS (public.sb_num(raw->>'loanSeq')) STORED,
    ADD COLUMN IF NOT EXISTS "walletLoan"     NUMERIC GENERATED ALWAYS AS (public.sb_num(raw->>'walletLoan')) STORED,
    ADD COLUMN IF NOT EXISTS "walletBorrowed" NUMERIC GENERATED ALWAYS AS (public.sb_num(raw->>'walletBorrowed')) STORED,
    ADD COLUMN IF NOT EXISTS "walletRepaid"   NUMERIC GENERATED ALWAYS AS (public.sb_num(raw->>'walletRepaid')) STORED,
    ADD COLUMN IF NOT EXISTS "walletLate"     NUMERIC GENERATED ALWAYS AS (public.sb_num(raw->>'walletLate')) STORED,
    ADD COLUMN IF NOT EXISTS "principalPaid"  NUMERIC GENERATED ALWAYS AS (public.sb_num(raw->>'principalPaid')) STORED,
    ADD COLUMN IF NOT EXISTS "refundID"       TEXT    GENERATED ALWAYS AS (raw->>'refundID') STORED,
    ADD COLUMN IF NOT EXISTS "refundPayer"    TEXT    GENERATED ALWAYS AS (raw->>'refundPayer') STORED,
    ADD COLUMN IF NOT EXISTS "refundTo"       TEXT    GENERATED ALWAYS AS (raw->>'refundTo') STORED,
    ADD COLUMN IF NOT EXISTS "execID"         TEXT    GENERATED ALWAYS AS (raw->>'execID') STORED,
    ADD COLUMN IF NOT EXISTS "advertRoot"     TEXT    GENERATED ALWAYS AS (raw->>'advertRoot') STORED,
    ADD COLUMN IF NOT EXISTS "refereeTag"     TEXT    GENERATED ALWAYS AS (raw->>'refereeTag') STORED;

CREATE UNIQUE INDEX IF NOT EXISTS uq_blocks_refund_id ON public.blocks("refundID") WHERE "refundID" IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_blocks_exec_id   ON public.blocks("execID")   WHERE "execID" IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_blocks_loan_seq  ON public.blocks("loanWallet", "loanSeq")  WHERE "loanWallet" IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_blocks_loan_prev ON public.blocks("loanWallet", "loanPrev") WHERE "loanWallet" IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_blocks_trans_time      ON public.blocks("transTime");
CREATE INDEX IF NOT EXISTS idx_blocks_note_type       ON public.blocks("noteType");
CREATE INDEX IF NOT EXISTS idx_blocks_reference_key   ON public.blocks("referenceKey");
CREATE INDEX IF NOT EXISTS idx_blocks_block_ref       ON public.blocks("blockRef");
CREATE INDEX IF NOT EXISTS idx_blocks_split_id        ON public.blocks("splitID");
CREATE INDEX IF NOT EXISTS idx_blocks_chain_tag       ON public.blocks("chainTag");
CREATE INDEX IF NOT EXISTS idx_blocks_exchange_id     ON public.blocks(("exchangeNote"->>'exchangeID'));
CREATE INDEX IF NOT EXISTS idx_blocks_product_note_id ON public.blocks(("productNote"->>'exchangeID')) WHERE "productNote" IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_blocks_profit_key      ON public.blocks("profitKey") WHERE "profitKey" IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_blocks_share_of        ON public.blocks("shareOf") WHERE "shareOf" IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_blocks_profit_origin   ON public.blocks("profitOrigin") WHERE "profitOrigin" IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_blocks_item_of         ON public.blocks("itemOf") WHERE "itemOf" IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_blocks_next_recipient  ON public.blocks("nextRecipient") WHERE "nextRecipient" IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_blocks_sale_of         ON public.blocks("saleOf") WHERE "saleOf" IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_blocks_tax_of          ON public.blocks("taxOf") WHERE "taxOf" IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_blocks_sell_of         ON public.blocks("sellOf") WHERE "sellOf" IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_blocks_loan_wallet     ON public.blocks("loanWallet") WHERE "loanWallet" IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_blocks_refund_payer    ON public.blocks("refundPayer") WHERE "refundPayer" IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_blocks_refund_to       ON public.blocks("refundTo") WHERE "refundTo" IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_blocks_advert_root     ON public.blocks("advertRoot") WHERE "advertRoot" IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_blocks_referee_tag     ON public.blocks("refereeTag") WHERE "refereeTag" IS NOT NULL;

-- ── exchange_notes ──
ALTER TABLE public.exchange_notes
    ADD COLUMN IF NOT EXISTS "stockID"    TEXT,
    ADD COLUMN IF NOT EXISTS "motherKey"  TEXT,
    ADD COLUMN IF NOT EXISTS "creditType" TEXT,
    ADD COLUMN IF NOT EXISTS "rankPref"   TEXT,
    ADD COLUMN IF NOT EXISTS "transType"  TEXT,
    ADD COLUMN IF NOT EXISTS "updated_at" TIMESTAMPTZ DEFAULT NOW();
CREATE INDEX IF NOT EXISTS idx_exchange_notes_note_type ON public.exchange_notes("noteType");
CREATE INDEX IF NOT EXISTS idx_exchange_notes_stock_id  ON public.exchange_notes("stockID");

-- ── budgets: periods are text such as "1 weeks" ──
ALTER TABLE public.budgets ALTER COLUMN "budgetSpread" TYPE TEXT USING "budgetSpread"::TEXT;
ALTER TABLE public.budgets ALTER COLUMN recursion TYPE TEXT USING recursion::TEXT;
ALTER TABLE public.budgets
    ADD COLUMN IF NOT EXISTS "bondDuration" TEXT,
    ADD COLUMN IF NOT EXISTS config JSONB;
CREATE INDEX IF NOT EXISTS idx_budgets_type ON public.budgets("budgetType");

-- ── products: profit sharing settings ──
ALTER TABLE public.products
    ADD COLUMN IF NOT EXISTS "stockID"           TEXT,
    ADD COLUMN IF NOT EXISTS "profitRate"        NUMERIC,
    ADD COLUMN IF NOT EXISTS "profitForward"     NUMERIC,
    ADD COLUMN IF NOT EXISTS "profitLimit"       NUMERIC,
    ADD COLUMN IF NOT EXISTS "profitExpiry"      TEXT,
    ADD COLUMN IF NOT EXISTS "profitMinPurchase" NUMERIC,
    ADD COLUMN IF NOT EXISTS "profitMinAge"      TEXT,
    ADD COLUMN IF NOT EXISTS "profitScope"       TEXT,
    ADD COLUMN IF NOT EXISTS "profitMaxHops"     INTEGER,
    ADD COLUMN IF NOT EXISTS "profitOncePerNote" BOOLEAN,
    ADD COLUMN IF NOT EXISTS config              JSONB;

-- ── adverts ──
ALTER TABLE public.adverts
    ADD COLUMN IF NOT EXISTS expiry       TEXT,
    ADD COLUMN IF NOT EXISTS "viewerRule" TEXT,
    ADD COLUMN IF NOT EXISTS config       JSONB;

-- ── agreements: periods are text such as "2 weeks" ──
ALTER TABLE public.agreements ALTER COLUMN "payPeriod"      TYPE TEXT USING "payPeriod"::TEXT;
ALTER TABLE public.agreements ALTER COLUMN "interestSpread" TYPE TEXT USING "interestSpread"::TEXT;
ALTER TABLE public.agreements ADD COLUMN IF NOT EXISTS config JSONB;

-- ── updated_at on exchange notes ──
DROP TRIGGER IF EXISTS trg_exchange_notes_updated_at ON public.exchange_notes;
CREATE TRIGGER trg_exchange_notes_updated_at BEFORE UPDATE ON public.exchange_notes
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

COMMIT;