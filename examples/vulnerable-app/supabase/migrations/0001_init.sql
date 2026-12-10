create table profiles (
  id uuid primary key,
  email text,
  role text default 'user',
  credits int default 0
);

alter table profiles enable row level security;
create policy "profiles are public" on profiles for all using (true) with check (true);
