SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: vector; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS vector WITH SCHEMA public;


--
-- Name: EXTENSION vector; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION vector IS 'vector data type and ivfflat and hnsw access methods';


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: ar_internal_metadata; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ar_internal_metadata (
    key character varying NOT NULL,
    value character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: note_links; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.note_links (
    id bigint NOT NULL,
    source_note_id bigint NOT NULL,
    target_note_id bigint,
    target_text character varying NOT NULL,
    display_text character varying,
    is_proposal boolean DEFAULT false NOT NULL,
    resolved boolean DEFAULT false NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: note_links_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.note_links_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: note_links_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.note_links_id_seq OWNED BY public.note_links.id;


--
-- Name: notes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notes (
    id bigint NOT NULL,
    path character varying NOT NULL,
    slug character varying NOT NULL,
    title character varying,
    area character varying,
    trust_tier integer,
    origin character varying,
    source_type character varying,
    source_key character varying,
    captured_at timestamp(6) without time zone,
    produced_at timestamp(6) without time zone,
    agent character varying,
    model character varying,
    session character varying,
    produced_by_task text,
    aliases character varying[] DEFAULT '{}'::character varying[],
    frontmatter jsonb DEFAULT '{}'::jsonb NOT NULL,
    body text,
    content_hash character varying,
    embedding public.vector(384),
    indexed_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    tsv tsvector GENERATED ALWAYS AS (to_tsvector('simple'::regconfig, (((COALESCE(title, ''::character varying))::text || ' '::text) || COALESCE(body, ''::text)))) STORED
);


--
-- Name: notes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.notes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: notes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.notes_id_seq OWNED BY public.notes.id;


--
-- Name: raw_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.raw_items (
    id bigint NOT NULL,
    path character varying NOT NULL,
    title character varying,
    source_type character varying,
    source_key character varying,
    captured_at timestamp(6) without time zone,
    trust_tier integer,
    origin character varying,
    body text,
    content_hash character varying,
    status character varying DEFAULT 'captured'::character varying NOT NULL,
    ingested_note_ids bigint[] DEFAULT '{}'::bigint[],
    indexed_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: raw_items_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.raw_items_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: raw_items_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.raw_items_id_seq OWNED BY public.raw_items.id;


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);


--
-- Name: note_links id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.note_links ALTER COLUMN id SET DEFAULT nextval('public.note_links_id_seq'::regclass);


--
-- Name: notes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notes ALTER COLUMN id SET DEFAULT nextval('public.notes_id_seq'::regclass);


--
-- Name: raw_items id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raw_items ALTER COLUMN id SET DEFAULT nextval('public.raw_items_id_seq'::regclass);


--
-- Name: ar_internal_metadata ar_internal_metadata_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ar_internal_metadata
    ADD CONSTRAINT ar_internal_metadata_pkey PRIMARY KEY (key);


--
-- Name: note_links note_links_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.note_links
    ADD CONSTRAINT note_links_pkey PRIMARY KEY (id);


--
-- Name: notes notes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notes
    ADD CONSTRAINT notes_pkey PRIMARY KEY (id);


--
-- Name: raw_items raw_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raw_items
    ADD CONSTRAINT raw_items_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: index_note_links_on_resolved; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_note_links_on_resolved ON public.note_links USING btree (resolved);


--
-- Name: index_note_links_on_source_note_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_note_links_on_source_note_id ON public.note_links USING btree (source_note_id);


--
-- Name: index_note_links_on_target_note_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_note_links_on_target_note_id ON public.note_links USING btree (target_note_id);


--
-- Name: index_note_links_on_target_text; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_note_links_on_target_text ON public.note_links USING btree (target_text);


--
-- Name: index_notes_on_area; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_notes_on_area ON public.notes USING btree (area);


--
-- Name: index_notes_on_content_hash; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_notes_on_content_hash ON public.notes USING btree (content_hash);


--
-- Name: index_notes_on_embedding; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_notes_on_embedding ON public.notes USING hnsw (embedding public.vector_cosine_ops);


--
-- Name: index_notes_on_path; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_notes_on_path ON public.notes USING btree (path);


--
-- Name: index_notes_on_slug; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_notes_on_slug ON public.notes USING btree (slug);


--
-- Name: index_notes_on_tsv; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_notes_on_tsv ON public.notes USING gin (tsv);


--
-- Name: index_raw_items_on_path; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_raw_items_on_path ON public.raw_items USING btree (path);


--
-- Name: index_raw_items_on_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_raw_items_on_status ON public.raw_items USING btree (status);


--
-- Name: note_links fk_rails_28b9ac6b4e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.note_links
    ADD CONSTRAINT fk_rails_28b9ac6b4e FOREIGN KEY (target_note_id) REFERENCES public.notes(id);


--
-- Name: note_links fk_rails_dfb5d04224; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.note_links
    ADD CONSTRAINT fk_rails_dfb5d04224 FOREIGN KEY (source_note_id) REFERENCES public.notes(id);


--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

INSERT INTO "schema_migrations" (version) VALUES
('20260609091942'),
('20260609091940'),
('20260609091939'),
('20260609091938');

