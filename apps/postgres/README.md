# The Scriptorium: how-to

One PostgreSQL 18 server for every app in the cluster. Each app gets **its own database** and **its own login role**,
and no app can see another app's data. This page is the hands-on part: getting in, adding an app, everyday chores.
Every command runs on **node1**.

## The words, in 30 seconds

- **Server** (PostgreSQL itself calls it a *cluster*): the one running PostgreSQL, the pod `postgres-0`.
- **Database**: one per app, named after it, e.g. `vaultwarden`. An app can't reach into another app's database.
- **Role**: a login, i.e. a user name and a password. One per app, with the same name as its database.
- **Schema**: a folder of tables *inside* a database. Every database comes with one called `public`, owned by whoever
  owns the database, so the app creates its own tables there on its first start. Don't create schemas by hand unless
  the app's docs ask for one.

## What's where

| What | Where |
|---|---|
| The pod | `postgres-0` in namespace `postgres` |
| The address apps use | `postgres.postgres.svc:5432` |
| The data | the iSCSI volume `pg18-infra` (zvol `issd/k3s-iscsi/pg18-infra` on hyve00) |
| The superuser `postgres`'s password | sealed in `superuser.sops.yaml`; you rarely need it (see Getting in) |
| The version | `statefulset.yaml`, image `postgres:18.7-trixie` |

Databases and roles live on the volume, not in git. You create them once, and they survive pod restarts and a rebuild
of the nodes.

## Getting in

```bash
kubectl -n postgres exec -it postgres-0 -- psql -U postgres
```

It doesn't ask for a password: inside the pod, psql talks over a Unix socket, the one trusted door. Every network
connection needs a password, even one from 127.0.0.1 inside the pod or through `kubectl port-forward`.

Inside psql:

| Type | To |
|---|---|
| `\l` | list the databases (`\l name` for one) |
| `\du` | list the roles (`\du name` for one) |
| `\c name` | switch to database `name` |
| `\dt` | list the tables in the current database |
| `\conninfo` | show who you are logged in as, and where |
| `\q` | quit |

One command without the interactive shell: `kubectl -n postgres exec postgres-0 -- psql -U postgres -c '\l'`.

## A new app: database and role

The example is `vaultwarden`. For another app, change only the `APP=` line.

**0. Pick the name.** Lowercase letters, digits and `_`, starting with a letter. No hyphens: `my-app` is a syntax
error in SQL, so use `my_app` (the app's namespace can still be `my-app`).

```bash
APP=vaultwarden
```

**1. Make a password** on your workstation, and save it in your password manager right away:

```bash
openssl rand -hex 32
```

Hex (only `0-9` and `a-f`), because the password ends up inside a URL in step 5, and hex has no character that a URL
or a shell would mangle.

**2. Create the role and the database.** On node1, with `APP` set:

```bash
kubectl -n postgres exec -i postgres-0 -- psql -v ON_ERROR_STOP=1 -U postgres <<EOF
CREATE ROLE $APP LOGIN;
CREATE DATABASE $APP OWNER $APP;
REVOKE ALL ON DATABASE $APP FROM PUBLIC;
EOF
```

It prints `CREATE ROLE`, `CREATE DATABASE`, `REVOKE`. Line by line:

- `CREATE ROLE … LOGIN`: the app's login. It has no password yet, so nobody can log in with it yet.
- `CREATE DATABASE … OWNER …`: the app's database, owned by the app's role. The owner may do anything inside it,
  including creating its tables in `public`.
- `REVOKE ALL … FROM PUBLIC`: by default, PostgreSQL lets *every* role connect to a new database. This closes it, so
  only the owner (and the superuser) gets in.
- `ON_ERROR_STOP=1`: stop at the first error instead of carrying on with the next line.

**3. Set the password.** psql asks for it twice; paste the one from step 1 both times:

```bash
kubectl -n postgres exec -it postgres-0 -- psql -U postgres -c "\password $APP"
```

`\password` hashes the password before it leaves psql, so the plain password never reaches the server. Never put a
password into SQL (`CREATE ROLE … PASSWORD '…'`): if that statement fails, say because the role already exists,
PostgreSQL writes the whole statement, password included, into its log, where `kubectl logs` shows it to anyone
who looks.

**4. Check it.**

```bash
kubectl -n postgres exec postgres-0 -- psql -U postgres -c "\l $APP" -c "\du $APP"
```

`Owner` is the app's name, and `Access privileges` shows only `vaultwarden=CTc/vaultwarden`: the owner and nobody
else. `\du` lists the role with empty `Attributes`, which means a plain login, not a superuser.

Then log in the way the app will, over the network, with the password from your password manager:

```bash
kubectl -n postgres exec -it postgres-0 -- psql "postgresql://$APP@127.0.0.1:5432/$APP" -c '\conninfo'
```

It asks `Password for user vaultwarden:`. A table with `Client User | vaultwarden` and `Password Used | true` means
the password is right.

**5. Hand it to the app.** The app connects with this URL:

```
postgresql://vaultwarden:<password>@postgres.postgres.svc:5432/vaultwarden
```

- The URL holds the password, so it goes into git only sealed: main README, *Sealing a Scroll*.
- The app's namespace needs the label `postgres-access: "true"`, and the app's `network-policy.yaml` needs its own way
  out to `postgres` on 5432: main README, *Walling in an app*. Without both, the app doesn't get an error, it just
  times out.

## Chores

**Change an app's password.** Make a new one (step 1) and set it (step 3). Seal the new URL into the app's
`*.sops.yaml` and push. Then restart the app, because it reads the URL only when it starts:

```bash
kubectl -n <namespace> rollout restart statefulset/<app>   # or deployment/<app>
```

Between the `\password` and the restart, the app's new connections fail.

**Is the app connected?** One row per open connection; your own query shows up as `postgres`:

```bash
kubectl -n postgres exec postgres-0 -- psql -U postgres -c \
  "SELECT datname, usename, client_addr, state FROM pg_stat_activity WHERE backend_type = 'client backend'"
```

**Remove an app's database.** This is for good, and there's no backup yet. Take the app out of git first (its Flux
Kustomization), so nothing reconnects. Then, with `APP` set:

```bash
kubectl -n postgres exec -i postgres-0 -- psql -v ON_ERROR_STOP=1 -U postgres <<EOF
DROP DATABASE $APP WITH (FORCE);
DROP ROLE $APP;
EOF
```

`WITH (FORCE)` closes any connections that are still open.

## When it goes wrong

| Message | Meaning |
|---|---|
| `role "…" already exists` (step 2) | Step 2 ran before. Check with step 4, then carry on from step 3. |
| `syntax error at or near "-"` | A hyphen in the name. Use `_` (step 0). |
| `password authentication failed for user "…"` | The app's sealed URL holds a different password from the one set in step 3. Set it again (step 3), or re-seal the URL. |
| `User does not have CONNECT privilege` | The URL names a role that doesn't own the database. |
| The app times out connecting | The walls: the namespace label or the egress rule is missing (step 5). Main README, *Watching the walls*, shows what was dropped. |
