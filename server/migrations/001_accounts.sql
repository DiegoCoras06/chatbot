CREATE SCHEMA IF NOT EXISTS socrates;

CREATE TABLE IF NOT EXISTS socrates.profiles (
  user_id text PRIMARY KEY CHECK (char_length(user_id) BETWEEN 1 AND 128),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS socrates.conversations (
  id uuid PRIMARY KEY,
  owner_id text NOT NULL REFERENCES socrates.profiles(user_id) ON DELETE CASCADE,
  case_id text NOT NULL,
  title text NOT NULL CHECK (char_length(title) BETWEEN 1 AND 100),
  stage smallint NOT NULL DEFAULT 0 CHECK (stage BETWEEN 0 AND 5),
  version integer NOT NULL DEFAULT 0 CHECK (version BETWEEN 0 AND 200),
  has_proposal boolean NOT NULL DEFAULT false,
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS conversations_owner_recent
  ON socrates.conversations (owner_id, updated_at DESC, id DESC);

CREATE TABLE IF NOT EXISTS socrates.turns (
  conversation_id uuid NOT NULL REFERENCES socrates.conversations(id) ON DELETE CASCADE,
  sequence integer NOT NULL CHECK (sequence BETWEEN 1 AND 200),
  request_id uuid NOT NULL,
  message text NOT NULL CHECK (char_length(message) BETWEEN 1 AND 1800),
  intent text NOT NULL CHECK (intent IN ('dialogo', 'pista', 'revision')),
  reply jsonb NOT NULL CHECK (jsonb_typeof(reply) = 'object'),
  resulting_stage smallint NOT NULL CHECK (resulting_stage BETWEEN 0 AND 5),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (conversation_id, sequence),
  UNIQUE (conversation_id, request_id)
);
