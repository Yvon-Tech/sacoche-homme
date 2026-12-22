-- Si l'ancienne table "commandes" existe et ne contient aucune vraie commande, décommentez la ligne suivante :
-- drop table if exists public.commandes cascade;

-- Liste des produits et de leurs prix (le prix est fixé ici, côté serveur)
create table if not exists public.produits(nom text primary key, prix int not null check(prix>0));
insert into public.produits values('Sacoche Homme',13000) on conflict do nothing;
alter table public.produits enable row level security;
revoke all on public.produits from anon, authenticated;

create table public.commandes(
 id uuid primary key default gen_random_uuid(),
 created_at timestamptz not null default now(),
 produit text not null,
 nom text not null check(length(nom) between 2 and 100),
 telephone text not null check(length(telephone) between 8 and 20),
 ville text not null check(length(ville)<=80),
 quartier text not null check(length(quartier)<=80),
 variantes jsonb not null check(jsonb_typeof(variantes)='object' and length(variantes::text)<500),
 quantite_totale int not null default 0,
 heure_livraison text not null check(length(heure_livraison)<=20),
 note text check(length(note)<=500),
 prix_unitaire int not null default 0,
 montant_total int generated always as (quantite_totale*prix_unitaire) stored,
 statut text not null default 'Nouvelle commande' check(statut in ('Nouvelle commande','En cours','Livré','Annulé'))
);

create or replace function public.prep_commande() returns trigger
language plpgsql security definer set search_path='' as $$
declare p int; t int;
begin
 select prix into p from public.produits where nom=new.produit;
 if p is null then raise exception 'produit inconnu'; end if;
 if exists(select 1 from jsonb_each_text(new.variantes) where value !~ '^[0-9]{1,2}$') then raise exception 'quantité invalide'; end if;
 select coalesce(sum(value::int),0) into t from jsonb_each_text(new.variantes);
 if t<1 or t>50 then raise exception 'quantité invalide'; end if;
 new.quantite_totale:=t; new.prix_unitaire:=p; new.statut:='Nouvelle commande';
 return new;
end $$;
create trigger avant_commande before insert on public.commandes for each row execute function public.prep_commande();

alter table public.commandes enable row level security;
revoke all on public.commandes from anon, authenticated;
grant insert(produit,nom,telephone,ville,quartier,variantes,heure_livraison,note) on public.commandes to anon;
create policy ajout on public.commandes for insert to anon with check(true);

create schema if not exists private;
create table if not exists private.acces(cle text);
insert into private.acces select replace(gen_random_uuid()::text||gen_random_uuid()::text,'-','') where not exists(select 1 from private.acces);

create or replace function public.admin_liste(p_cle text) returns setof public.commandes
language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from private.acces where cle=p_cle) then raise exception 'refus'; end if;
 return query select * from public.commandes order by created_at desc;
end $$;
create or replace function public.admin_statut(p_cle text,p_id uuid,p_statut text) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from private.acces where cle=p_cle) then raise exception 'refus'; end if;
 update public.commandes set statut=p_statut where id=p_id;
end $$;

-- Pour ajouter un nouveau produit plus tard :
-- insert into public.produits values('Nom exact du produit', 15000);

-- Copiez la clé affichée : elle complète votre lien admin
select cle from private.acces;
