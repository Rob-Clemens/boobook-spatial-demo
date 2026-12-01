# Step 1. Getting and cleaning occurrence records

**Goal:** a clean list of places where Southern Boobooks have been recorded,
ready to match with satellite data. Step 3 uses the matched table.

## What to install

**R** (version 4.2 or newer) and two packages. No accounts are needed, only
an internet connection.

```r
install.packages(c("httr", "jsonlite"))
```

| Package | Used for |
|---|---|
| `httr` | Sending requests to the Atlas of Living Australia |
| `jsonlite` | Reading the replies |

## Run it

In RStudio, open the project file, open a script and click *Source*. Or use
`Rscript` from a terminal, started in this folder or in the project folder.

```
Rscript 01_download_ala_records.R      # about 2 minutes
Rscript 02_clean_records.R             # a few seconds
```

## What the two scripts do

| Script | What it does | What it makes |
|---|---|---|
| [`01_download_ala_records.R`](01_download_ala_records.R) | Asks the Atlas of Living Australia for every Boobook record in the study area located to 500 m or better | `outputs/boobook_ala_raw.csv` |
| [`02_clean_records.R`](02_clean_records.R) | Removes repeats, checks precision, caps the number of points, draws two pictures | `outputs/boobook_presence_points.csv` and two figures |

## The tables this step makes

Both are in [`outputs/`](outputs), frozen as we downloaded them on
29 November 2026, so the later steps run without this one. Running the
scripts replaces them with today's records.

**`boobook_presence_points.csv`**: one row per distinct place, 2,574 rows.

| lon | lat | year | uncertainty_m | data_resource | licence | record_id |
|---|---|---|---|---|---|---|
| 153.33083 | -29.185 | 2001 | 100 | BirdLife Australia, Birdata | CC-BY-NC 3.0 (Int) | 9b878195-... |
| 151.33666 | -29.18056 | 1999 | 100 | BirdLife Australia, Birdata | CC-BY-NC 3.0 (Int) | 930472f7-... |
| 150.975179 | -29.169373 | 2022 | 5 | BirdLife Australia, Birdata | CC-BY-NC 3.0 (Int) | 54310a75-... |

| Column | Meaning |
|---|---|
| `lon`, `lat` | Where the Boobook was recorded, in degrees |
| `year` | The year of the record |
| `uncertainty_m` | How precisely the place is known, in metres, as stated by the supplier |
| `data_resource` | Who supplied the record to the Atlas |
| `licence` | The licence that record is shared under |
| `record_id` | The Atlas's identifier. See the record at `https://biocache.ala.org.au/occurrences/` followed by this identifier |

**`boobook_ala_raw.csv`** is the download before cleaning: 4,734 records,
with the date of each.

These tables are not ours. Each row keeps the licence in its `licence`
column, and many allow non-commercial use only. Three of the records we
downloaded carried a licence that does not allow changed versions to be
shared at all (NoDerivatives). The download script leaves such records
out, so they are not in these tables. See
[`../data/README.md`](../data/README.md).

## What you should get

When we ran this on 29 November 2026:

- 4,737 records downloaded
- 3 left out, because their licence does not allow changed versions
- 2,160 repeats at exactly the same spot removed
- **2,574 presence points** kept

Your numbers will be a little higher, because people add records every day.

![Map of the presence points](figures/boobook_records_map.png)

![Records by year](figures/boobook_records_by_year.png)

## Three things to notice

1. **Records follow people.** Points crowd around Brisbane, the coasts and
   Toowoomba. That is where observers live, not only where owls live. A
   model that ignores this learns "owls like suburbs". Step 3 shows one way
   to deal with it, and how far that gets you.
2. **Precision matters.** We only keep records located to 500 m or better,
   because the satellite data are looked up in 10 m squares. A vague
   location would be matched to the wrong forest.
3. **Every record keeps its own licence.** The download prints a table of
   the licences. Most Boobook records here come from BirdLife Australia's
   Birdata, Queensland's WildNet and iNaturalist, and many are licensed for
   non-commercial use only. That is why the frozen tables here carry the
   supplier and licence of every row, and why they are not covered by the
   licence on the code.

## Things to try

- Change `species` at the top of the download script to another animal.
- Set `min_year <- 2017` in the cleaning script, so that every record dates
  from the period the satellite data cover. How many points do you lose?
- For a threatened species, look at the "decimal places" table the cleaning
  script prints. The Atlas deliberately blurs the locations of some
  sensitive species, and those records should not be used at 10 m.

## A limit to know about

The Atlas search used here stops at 5,000 records. The Boobook has fewer
than that in our study area, so nothing is missed. For a species with more,
use the Atlas's own download page, which emails you a file with a DOI that
you can cite. R users can also look at the Atlas's own R package,
[galah](https://galah.ala.org.au/R/), which does this for you once you
register an email address with the Atlas.

## Credit

Records are from the [Atlas of Living Australia](https://www.ala.org.au),
supplied by the organisations listed in the download. Please credit both the
Atlas and those data providers if you use the records.
