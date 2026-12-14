# Setup guide

Builds the whole project on your computer: about 10 minutes the first time (mostly installing PostgreSQL), then 1-3 minutes per run.

## Windows (PowerShell)

### 1. Install the tools (once)

* **PostgreSQL:** download the Windows installer from <https://www.postgresql.org/download/windows/> (the EDB installer) and run it. Keep the default port **5432**, **remember the password** you set for the `postgres` user, and untick Stack Builder at the end. pgAdmin is installed with it.
* **Git:** if `git --version` gives an error in PowerShell, install it with `winget install --id Git.Git -e`, then close and reopen PowerShell.

### 2. Get the project and the data

```powershell
cd $HOME\Documents
git clone https://github.com/FatimaAmlis98/olist-ecommerce-sql-analysis.git
cd olist-ecommerce-sql-analysis
powershell -ExecutionPolicy Bypass -File scripts\download_data.ps1
```

The script downloads the 9 CSVs (~120 MB) from Olist's public GitHub into `data\raw\`. Alternative: download the ZIP from [Kaggle](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) and extract the CSVs into `data\raw\`.

### 3. Build the database

```powershell
# Make psql available in this window (finds the newest installed PostgreSQL)
$pg = (Get-ChildItem "C:\Program Files\PostgreSQL" | Sort-Object { [int]$_.Name } -Descending | Select-Object -First 1).FullName
$env:Path += ";$pg\bin"
$env:PGCLIENTENCODING = "UTF8"

psql -U postgres -c "CREATE DATABASE olist;"
psql -U postgres -d olist -f sql/run_all.sql
```

`psql` asks for the `postgres` password each time. Stay in the repository folder: the load script uses relative paths.

### 4. Check it worked

```powershell
psql -U postgres -d olist -c "SELECT * FROM analytics.monthly_revenue ORDER BY purchase_month;"
```

You should see 20 months, from 2017-01 (about R$127k) to 2018-08 (about R$986k). The CSVs in `results\` are regenerated on every run.

## macOS / Linux

```bash
# macOS: brew install postgresql@16 && brew services start postgresql@16
git clone https://github.com/FatimaAmlis98/olist-ecommerce-sql-analysis.git
cd olist-ecommerce-sql-analysis
bash scripts/download_data.sh
createdb olist            # or: psql -U postgres -c "CREATE DATABASE olist;"
psql -d olist -f sql/run_all.sql
```

## Troubleshooting

| Problem | Fix |
|---|---|
| `psql : The term 'psql' is not recognized` | Run the two `$pg` / `$env:Path` lines from step 3 again (they only last for that PowerShell window). |
| `password authentication failed` | Use the password you chose during the PostgreSQL install. |
| `data/raw/...csv: No such file or directory` | You are not in the repository root, or the download step did not run. |
| `database "olist" already exists` | Fine. Skip that line; `run_all.sql` rebuilds everything inside it. |
| `character with byte sequence ... has no equivalent in encoding "WIN1252"` | Run `$env:PGCLIENTENCODING = "UTF8"` and retry. |

## Running one query at a time

After `run_all.sql` has run once, each analysis file can be re-run on its own, for example:

```powershell
psql -U postgres -d olist -f sql/04_analysis/04_review_vs_delay.sql
```

Or open it in pgAdmin's Query Tool (connect to database `olist`) and press F5.
