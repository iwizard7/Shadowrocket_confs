-- Permute 3 clone — local SQLite schema (GRDB migrations mirror this file)
-- Single-user desktop app: no RLS, no user_id; the app's data layer is the
-- only writer. All timestamps are UTC ISO-8601 text (SQLite has no timestamptz).

-- media kinds / card states from recon S01, S03, S06
create table groups (
  id            text primary key default (lower(hex(randomblob(16)))),
  name          text not null,
  media_type    text not null default 'auto'
                check (media_type in ('auto','video','audio','image')),
  output_format text not null,               -- e.g. 'mp4', 'mp3', 'png'
  sort_order    integer not null default 0,
  auto_start    integer not null default 1,  -- drop -> convert with no clicks (F01)
  created_at    text not null default (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  updated_at    text not null default (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
create index on groups (sort_order);

create table media_files (
  id           text primary key default (lower(hex(randomblob(16)))),
  group_id     text not null references groups(id) on delete cascade, -- one file, one group
  source_path  text not null,
  source_name  text not null,
  media_type   text not null check (media_type in ('video','audio','image','unknown')),
  state        text not null default 'waiting'
               check (state in ('waiting','running','paused','done','error','canceled')),
  progress_pct real not null default 0 check (progress_pct between 0 and 100),
  eta_seconds  integer,                      -- null unless running
  error_reason text,
  overrides    text not null default '{}',   -- per-file settings beat group (S05)
  thumbnail    blob,                         -- 512px jpg, generated off main thread
  output_path  text,                         -- set when done; collision-renamed
  created_at   text not null default (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  updated_at   text not null default (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
create index on media_files (group_id, state);
create index on media_files (state) where state in ('running','paused'); -- queue-recovery + restart reset
create unique index on media_files (source_path) where state in ('waiting','running','paused');
-- hard constraint: the same file is never queued twice concurrently (F01 edge: double-drop)

create table customizations (
  id         text primary key default (lower(hex(randomblob(16)))),
  group_id   text not null references groups(id) on delete cascade,
  kind       text not null
             check (kind in ('stitch','restrict_size','crop','trim')),
  params     text not null default '{}',     -- kind-specific args for buildArgs()
  sort_order integer not null default 0,
  created_at text not null default (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
create index on customizations (group_id, sort_order);

create table presets (
  id         text primary key default (lower(hex(randomblob(16)))),
  name       text not null,
  category   text not null default 'Custom', -- builtin categories from S04 menu
  media_type text not null check (media_type in ('video','audio','image')),
  format     text not null,
  params     text not null default '{}',     -- quality, bitrate, resolution, device
  is_builtin integer not null default 0,
  sort_order integer not null default 0,
  created_at text not null default (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  unique (name, category)
);

-- output_path is unique for successful runs: collision handling must rename
-- ("name 2.ext") BEFORE insert; the DB enforces no silent overwrite (F01 edge).
create table history_entries (
  id          text primary key default (lower(hex(randomblob(16)))),
  media_file_id text references media_files(id) on delete set null, -- keep history if card cleared
  source_path text not null,
  output_path text not null,
  preset_id   text references presets(id) on delete set null,
  group_id    text references groups(id) on delete set null,
  bytes_out   integer,
  duration_ms integer,
  finished_at text not null,
  created_at  text not null default (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
create index on history_entries (finished_at desc);       -- history view sort
create unique index on history_entries (output_path);     -- no two runs own one file

create table schedules (
  id          text primary key default (lower(hex(randomblob(16)))),
  trigger     text not null check (trigger in ('daily','weekly','watch_folder')),
  trigger_params text not null default '{}',  -- time/day or folder path
  group_ids   text not null default '[]',     -- json array of groups.id
  enabled     integer not null default 1,
  last_fired_at text,
  created_at  text not null default (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
create index on schedules (enabled);

-- key-value app settings (output destination + security-scoped bookmark data,
-- concurrency slots, appearance). Not an entity, deliberately untyped.
create table settings (
  key        text primary key,
  value      text not null,
  updated_at text not null default (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
