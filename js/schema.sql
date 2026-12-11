-- ============================================================
-- SCRIPTBILL SCHEMA (fresh install: drops and recreates every table)
-- For a live server use scriptbill_migration.sql instead.
--
-- How blocks are stored
--   * Every block is one row. "raw" holds the whole block exactly as it was sent.
--   * Fields every block has are real columns, written by saveBlock.
--   * Fields only some blocks have (product, loan, tax, refund, referral ...) are generated
--     from "raw", so they're always in step with the block and saveBlock never has to know them.
--   * Every block carries its credit's exchange note. Only product and stock blocks carry a
--     product note, a productID and the product chain IDs, so those are nullable.
-- ============================================================

DROP TABLE IF EXISTS
    public.agreements,
    public.adverts,
    public.products,
    public.budgets,
    public.exchange_notes,
    public.blocks,
    public.notes
CASCADE;
DROP FUNCTION IF EXISTS public.set_updated_at() CASCADE;
DROP FUNCTION IF EXISTS public.sb_num(TEXT) CASCADE;

-- text to number, NULL when the text isn't a number (generated columns can't fail on bad input)
CREATE OR REPLACE FUNCTION public.sb_num(t TEXT) RETURNS NUMERIC
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE WHEN t ~ '^[[:space:]]*-?[0-9]+([.][0-9]+)?([eE][-+]?[0-9]+)?[[:space:]]*$' THEN t::NUMERIC ELSE NULL END
$$;

-- ============================================================
-- BLOCKS
-- ============================================================
CREATE TABLE public.blocks (
    id                      BIGSERIAL PRIMARY KEY,

    -- note chain. formerBlockID is unique: a second block on the same parent is a fork.
    "blockID"               TEXT NOT NULL UNIQUE,
    "formerBlockID"         TEXT UNIQUE,
    "nextBlockID"           TEXT UNIQUE,

    -- hashes and signatures
    "noteHash"              TEXT,
    "transHash"             TEXT,
    "realHash"              TEXT,
    "totalHASH"             TEXT,
    "blockHash"             TEXT,
    "noteSign"              TEXT,
    "blockKey"              TEXT,
    "blockSign"             TEXT,

    -- the note as it was when the block was made
    "noteServer"            TEXT,
    "noteValue"             NUMERIC DEFAULT 0,
    "noteType"              TEXT,
    "noteID"                TEXT,
    "rankPref"              TEXT,
    "creditType"            TEXT,

    -- the transaction (transTime is NOT unique: two notes can transact in the same millisecond)
    "transType"             TEXT NOT NULL,
    "transValue"            NUMERIC DEFAULT 0,
    "transTime"             TEXT,
    "recipient"             TEXT,
    "expiry"                TEXT,
    "interestRate"          NUMERIC,
    "interestType"          TEXT,

    -- pairing: a sender's blockRef is shared by the blocks that receive it
    "referenceID"           TEXT,
    "referenceKey"          TEXT,
    "blockRef"              TEXT,
    "signRef"               TEXT,
    "splitID"               TEXT,

    -- wallet chain
    "walletHASH"            TEXT UNIQUE,
    "formerWalletHASH"      TEXT UNIQUE,
    "nextWalletHASH"        TEXT UNIQUE,
    "walletSign"            TEXT,

    -- agreements and budgets
    "agreements"            JSONB,
    "lastAgreeHash"         TEXT,
    "agreeHash"             TEXT,
    "agreement"             JSONB,
    "budgetRefs"            JSONB,
    "budgetID"              TEXT,

    -- exchange market: every block carries its credit's exchange note
    "exchangeNote"          JSONB NOT NULL DEFAULT '{}'::JSONB,
    "exBlockID"             TEXT UNIQUE,
    "exNextBlockID"         TEXT UNIQUE,
    "exFormerBlockID"       TEXT UNIQUE,

    -- product chain: product and stock blocks only
    "productID"             TEXT,
    "productBlockID"        TEXT UNIQUE,
    "productNextBlockID"    TEXT UNIQUE,
    "productFormerBlockID"  TEXT UNIQUE,

    -- the whole block
    "data"                  JSONB,
    "raw"                   JSONB NOT NULL,

    -- read from raw ------------------------------------------------
    "productNote"           JSONB   GENERATED ALWAYS AS (raw->'productNote') STORED,
    "chainTag"              TEXT    GENERATED ALWAYS AS (raw->>'chainTag') STORED,
    "rankCode"              TEXT    GENERATED ALWAYS AS (raw->>'rankCode') STORED,
    "splitOf"               TEXT    GENERATED ALWAYS AS (raw->>'splitOf') STORED,
    -- products and profit sharing
    "profitKey"             TEXT    GENERATED ALWAYS AS (raw->>'profitKey') STORED,
    "shareOf"               TEXT    GENERATED ALWAYS AS (raw->>'shareOf') STORED,
    "profitOrigin"          TEXT    GENERATED ALWAYS AS (raw->>'profitOrigin') STORED,
    -- budget item payments and public market notes
    "itemOf"                TEXT    GENERATED ALWAYS AS (raw->>'itemOf') STORED,
    "publicChain"           TEXT    GENERATED ALWAYS AS (raw->>'publicChain') STORED,
    "nextRecipient"         TEXT    GENERATED ALWAYS AS (raw->>'nextRecipient') STORED,
    "saleOf"                TEXT    GENERATED ALWAYS AS (raw->>'saleOf') STORED,
    "saleValue"             NUMERIC GENERATED ALWAYS AS (public.sb_num(raw->>'saleValue')) STORED,
    -- tax, stock offers
    "taxOf"                 TEXT    GENERATED ALWAYS AS (raw->>'taxOf') STORED,
    "sellOf"                TEXT    GENERATED ALWAYS AS (raw->>'sellOf') STORED,
    "bondType"              TEXT    GENERATED ALWAYS AS (raw->>'bondType') STORED,
    -- wallet loan chain
    "loanWallet"            TEXT    GENERATED ALWAYS AS (raw->>'loanWallet') STORED,
    "loanSign"              TEXT    GENERATED ALWAYS AS (raw->>'loanSign') STORED,
    "loanPrev"              TEXT    GENERATED ALWAYS AS (raw->>'loanPrev') STORED,
    "loanSeq"               NUMERIC GENERATED ALWAYS AS (public.sb_num(raw->>'loanSeq')) STORED,
    "walletLoan"            NUMERIC GENERATED ALWAYS AS (public.sb_num(raw->>'walletLoan')) STORED,
    "walletBorrowed"        NUMERIC GENERATED ALWAYS AS (public.sb_num(raw->>'walletBorrowed')) STORED,
    "walletRepaid"          NUMERIC GENERATED ALWAYS AS (public.sb_num(raw->>'walletRepaid')) STORED,
    "walletLate"            NUMERIC GENERATED ALWAYS AS (public.sb_num(raw->>'walletLate')) STORED,
    "principalPaid"         NUMERIC GENERATED ALWAYS AS (public.sb_num(raw->>'principalPaid')) STORED,
    -- refunds, agreement payments, adverts, referrals
    "refundID"              TEXT    GENERATED ALWAYS AS (raw->>'refundID') STORED UNIQUE,
    "refundPayer"           TEXT    GENERATED ALWAYS AS (raw->>'refundPayer') STORED,
    "refundTo"              TEXT    GENERATED ALWAYS AS (raw->>'refundTo') STORED,
    "execID"                TEXT    GENERATED ALWAYS AS (raw->>'execID') STORED UNIQUE,
    "advertRoot"            TEXT    GENERATED ALWAYS AS (raw->>'advertRoot') STORED,
    "refereeTag"            TEXT    GENERATED ALWAYS AS (raw->>'refereeTag') STORED,

    "created_at"            TIMESTAMPTZ DEFAULT NOW(),
    "updated_at"            TIMESTAMPTZ DEFAULT NOW()
);

-- one link per position in a wallet's loan chain
CREATE UNIQUE INDEX uq_blocks_loan_seq  ON public.blocks("loanWallet", "loanSeq")  WHERE "loanWallet" IS NOT NULL;
CREATE UNIQUE INDEX uq_blocks_loan_prev ON public.blocks("loanWallet", "loanPrev") WHERE "loanWallet" IS NOT NULL;

CREATE INDEX idx_blocks_trans_type      ON public.blocks("transType");
CREATE INDEX idx_blocks_trans_time      ON public.blocks("transTime");
CREATE INDEX idx_blocks_note_type       ON public.blocks("noteType");
CREATE INDEX idx_blocks_budget_id       ON public.blocks("budgetID");
CREATE INDEX idx_blocks_product_id      ON public.blocks("productID") WHERE "productID" IS NOT NULL;
CREATE INDEX idx_blocks_reference_id    ON public.blocks("referenceID");
CREATE INDEX idx_blocks_reference_key   ON public.blocks("referenceKey");
CREATE INDEX idx_blocks_block_ref       ON public.blocks("blockRef");
CREATE INDEX idx_blocks_split_id        ON public.blocks("splitID");
CREATE INDEX idx_blocks_chain_tag       ON public.blocks("chainTag");
CREATE INDEX idx_blocks_exchange_id     ON public.blocks(("exchangeNote"->>'exchangeID'));
CREATE INDEX idx_blocks_product_note_id ON public.blocks(("productNote"->>'exchangeID')) WHERE "productNote" IS NOT NULL;
CREATE INDEX idx_blocks_profit_key      ON public.blocks("profitKey") WHERE "profitKey" IS NOT NULL;
CREATE INDEX idx_blocks_share_of        ON public.blocks("shareOf") WHERE "shareOf" IS NOT NULL;
CREATE INDEX idx_blocks_profit_origin   ON public.blocks("profitOrigin") WHERE "profitOrigin" IS NOT NULL;
CREATE INDEX idx_blocks_item_of         ON public.blocks("itemOf") WHERE "itemOf" IS NOT NULL;
CREATE INDEX idx_blocks_next_recipient  ON public.blocks("nextRecipient") WHERE "nextRecipient" IS NOT NULL;
CREATE INDEX idx_blocks_sale_of         ON public.blocks("saleOf") WHERE "saleOf" IS NOT NULL;
CREATE INDEX idx_blocks_tax_of          ON public.blocks("taxOf") WHERE "taxOf" IS NOT NULL;
CREATE INDEX idx_blocks_sell_of         ON public.blocks("sellOf") WHERE "sellOf" IS NOT NULL;
CREATE INDEX idx_blocks_loan_wallet     ON public.blocks("loanWallet") WHERE "loanWallet" IS NOT NULL;
CREATE INDEX idx_blocks_refund_payer    ON public.blocks("refundPayer") WHERE "refundPayer" IS NOT NULL;
CREATE INDEX idx_blocks_refund_to       ON public.blocks("refundTo") WHERE "refundTo" IS NOT NULL;
CREATE INDEX idx_blocks_advert_root     ON public.blocks("advertRoot") WHERE "advertRoot" IS NOT NULL;
CREATE INDEX idx_blocks_referee_tag     ON public.blocks("refereeTag") WHERE "refereeTag" IS NOT NULL;

-- ============================================================
-- EXCHANGE NOTES (credit exchange notes and business product notes; one row each, latest state)
-- ============================================================
CREATE TABLE public.exchange_notes (
    id                      BIGSERIAL PRIMARY KEY,
    "blockID"               TEXT REFERENCES public.blocks("blockID") ON DELETE SET NULL,
    "walletID"              TEXT,
    "exchangeID"            TEXT NOT NULL UNIQUE,
    "exchangeKey"           TEXT UNIQUE,
    "budgetID"              TEXT,
    "stockID"               TEXT,
    "motherKey"             TEXT,
    "motherType"            TEXT,
    "motherValue"           NUMERIC DEFAULT 0,
    "creditType"            TEXT,
    "rankPref"              TEXT,
    "exchangeValue"         NUMERIC DEFAULT 0,
    "demandValue"           NUMERIC DEFAULT 0,
    "transValue"            NUMERIC DEFAULT 0,
    "noteType"              TEXT,
    "noteValue"             NUMERIC DEFAULT 0,
    "transType"             TEXT,
    "transTime"             TEXT,
    "noteID"                TEXT,
    "noteKey"               TEXT,
    "transKey"              JSONB,
    "noteServer"            TEXT,
    "noteHash"              TEXT,
    "transHash"             TEXT,
    "blockHash"             TEXT,
    "created_at"            TIMESTAMPTZ DEFAULT NOW(),
    "updated_at"            TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX idx_exchange_notes_note_type ON public.exchange_notes("noteType");
CREATE INDEX idx_exchange_notes_budget_id ON public.exchange_notes("budgetID");
CREATE INDEX idx_exchange_notes_stock_id  ON public.exchange_notes("stockID");
CREATE INDEX idx_exchange_notes_wallet_id ON public.exchange_notes("walletID");

-- ============================================================
-- BUDGETS (one row per budget, latest version)
-- ============================================================
CREATE TABLE public.budgets (
    id                      BIGSERIAL PRIMARY KEY,
    "blockID"               TEXT REFERENCES public.blocks("blockID") ON DELETE CASCADE,
    "budgetID"              TEXT NOT NULL UNIQUE,
    "budgetType"            TEXT,          -- business | governmental | personal | family
    "stockID"               TEXT UNIQUE,   -- business: ...STK, governmental: ...CRD
    name                    TEXT,
    value                   NUMERIC DEFAULT 0,
    max_exec                NUMERIC,
    "sleepingPartner"       TEXT,
    "workingPartner"        TEXT,
    "sleepingPartnerShare"  NUMERIC,
    "workingPartnerShare"   NUMERIC,
    "budgetItems"           JSONB,
    "budgetSign"            TEXT,
    "budgetRef"             TEXT,
    orientation             TEXT,
    recursion               TEXT,
    "budgetSpread"          TEXT,          -- a period such as "1 weeks"
    "budgetCredit"          TEXT,
    "bondDuration"          TEXT,
    "budgetDesc"            TEXT,
    "budgetImages"          JSONB,
    "budgetVideos"          JSONB,
    "companyRanks"          JSONB,
    "investorsHub"          JSONB,
    agreement               JSONB,
    config                  JSONB,         -- the whole budget agreement
    "created_at"            TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX idx_budgets_block_id ON public.budgets("blockID");
CREATE INDEX idx_budgets_type     ON public.budgets("budgetType");

-- ============================================================
-- PRODUCTS (one row per product, latest productConfig)
-- ============================================================
CREATE TABLE public.products (
    id                      BIGSERIAL PRIMARY KEY,
    "blockID"               TEXT REFERENCES public.blocks("blockID") ON DELETE CASCADE,
    "productID"             TEXT NOT NULL UNIQUE,
    "budgetID"              TEXT,
    "stockID"               TEXT,
    name                    TEXT,
    description             TEXT,
    value                   NUMERIC DEFAULT 0,
    units                   INTEGER DEFAULT 1,
    "totalUnits"            INTEGER DEFAULT 0,
    images                  JSONB,
    videos                  JSONB,
    "creditType"            TEXT,
    -- profit sharing settings (see productConfig)
    "profitRate"            NUMERIC,
    "profitForward"         NUMERIC,
    "profitLimit"           NUMERIC,
    "profitExpiry"          TEXT,
    "profitMinPurchase"     NUMERIC,
    "profitMinAge"          TEXT,
    "profitScope"           TEXT,
    "profitMaxHops"         INTEGER,
    "profitOncePerNote"     BOOLEAN,
    config                  JSONB,         -- the whole productConfig
    "created_at"            TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX idx_products_block_id  ON public.products("blockID");
CREATE INDEX idx_products_budget_id ON public.products("budgetID");
CREATE INDEX idx_products_name      ON public.products(name);

-- ============================================================
-- ADVERTS
-- ============================================================
CREATE TABLE public.adverts (
    id                      BIGSERIAL PRIMARY KEY,
    "blockID"               TEXT REFERENCES public.blocks("blockID") ON DELETE CASCADE,
    "advertID"              TEXT NOT NULL UNIQUE,
    "productID"             TEXT,
    viewers                 INTEGER DEFAULT 0,
    "viewersShare"          NUMERIC DEFAULT 0,
    publishers              INTEGER DEFAULT 0,
    "publishShare"          NUMERIC DEFAULT 0,
    scope                   TEXT,
    banner                  TEXT,
    video                   TEXT,
    interest                JSONB,
    expiry                  TEXT,
    "viewerRule"            TEXT,
    config                  JSONB,
    "created_at"            TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX idx_adverts_block_id   ON public.adverts("blockID");
CREATE INDEX idx_adverts_product_id ON public.adverts("productID");

-- ============================================================
-- AGREEMENTS (public agreements only; sealed ones stay inside "recipient")
-- ============================================================
CREATE TABLE public.agreements (
    id                      BIGSERIAL PRIMARY KEY,
    "blockID"               TEXT REFERENCES public.blocks("blockID") ON DELETE CASCADE,
    "agreeID"               TEXT NOT NULL UNIQUE,
    "agreeSign"             TEXT,
    "agreeKey"              TEXT,
    "senderSign"            TEXT,
    "senderID"              TEXT,
    "senderKey"             TEXT,
    "recieverID"            TEXT,
    "recieverKey"           TEXT,
    "maxExecTime"           TEXT,
    "agreeType"             TEXT,
    "ExecTime"              TEXT,
    value                   NUMERIC DEFAULT 0,
    "isPeriodic"            BOOLEAN DEFAULT FALSE,
    times                   INTEGER,
    "payTime"               TEXT,
    "payPeriod"             TEXT,          -- a period such as "2 weeks"
    "delayInterest"         NUMERIC,
    "interestType"          TEXT,
    "interestSpread"        TEXT,          -- a period such as "1 days"
    "interestRate"          NUMERIC,
    "timeStamp"             TEXT,
    "realNonce"             TEXT,
    "recieverSign"          TEXT,
    "quoteID"               TEXT,
    "sendAddress"           JSONB,
    config                  JSONB,         -- the whole agreement
    "created_at"            TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX idx_agreements_block_id    ON public.agreements("blockID");
CREATE INDEX idx_agreements_sender_id   ON public.agreements("senderID");
CREATE INDEX idx_agreements_reciever_id ON public.agreements("recieverID");

-- ============================================================
-- NOTES
-- ============================================================
CREATE TABLE public.notes (
    id                      BIGSERIAL PRIMARY KEY,
    "noteAddress"           TEXT UNIQUE,
    "walletHash"            TEXT UNIQUE,
    "data"                  JSONB,
    "created_at"            TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- updated_at
-- ============================================================
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_blocks_updated_at         BEFORE UPDATE ON public.blocks         FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE TRIGGER trg_exchange_notes_updated_at BEFORE UPDATE ON public.exchange_notes FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ============================================================
-- ROW LEVEL SECURITY (permissive: replace with your own rules)
-- ============================================================
ALTER TABLE public.blocks         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.exchange_notes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.budgets        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.adverts        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.agreements     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notes          ENABLE ROW LEVEL SECURITY;

CREATE POLICY "blocks_all"         ON public.blocks         FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "exchange_notes_all" ON public.exchange_notes FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "budgets_all"        ON public.budgets        FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "products_all"       ON public.products       FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "adverts_all"        ON public.adverts        FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "agreements_all"     ON public.agreements     FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "notes_all"          ON public.notes          FOR ALL USING (true) WITH CHECK (true);