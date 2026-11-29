# Step 1. Getting and cleaning occurrence records

**Goal:** a clean list of places where Southern Boobooks have been recorded,
ready to match with satellite data in step 2.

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

Run each script from inside this folder. In RStudio, open the script and
choose *Session > Set Working Directory > To Source File Location* first.

```
Rscript download_ala_records.R      # about 2 minutes
Rscript clean_records.R             # a few seconds
```

## What the two scripts do

| Script | What it does | What it makes |
|---|---|---|
| [`download_ala_records.R`](download_ala_records.R) | Asks the Atlas of Living Australia for every Boobook record in the study area located to 500 m or better | `outputs/boobook_ala_raw.csv` |
| [`clean_records.R`](clean_records.R) | Removes repeats, checks precision, caps the number of points, draws two pictures | `outputs/boobook_presence_points.csv` and two figures |

## What you should get

When we ran this on 29 November 2026:

- 4,737 records downloaded
- 2,160 repeats at exactly the same spot removed
- **2,577 presence points** kept

Your numbers will be a little higher, because people add records every day.

![Map of the presence points](figures/boobook_records_map.png)

![Records by year](figures/boobook_records_by_year.png)

## Three things to notice

1. **Records follow people.** Points crowd around Brisbane, the coasts and
   Toowoomba. That is where observers live, not only where owls live. A
   model that ignores this learns "owls like suburbs". Step 3 shows one way
   to deal with it, and how far that gets you.
2. **Precision matters.** We only keep records located to 500 m or better,
   because step 2 looks up satellite data in 10 m squares. A vague location
   would be matched to the wrong forest.
3. **Every record keeps its own licence.** The download prints a table of
   the licences. Most Boobook records here come from BirdLife Australia's
   Birdata, Queensland's WildNet and iNaturalist, and many are licensed for
   non-commercial use only. That is why this repository gives you a script
   to download the records yourself and does not include a copy of them.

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
