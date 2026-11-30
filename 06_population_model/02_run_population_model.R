#!/usr/bin/env Rscript
# Step 6b. Follow every territory through time.
#
# *** EVERY SURVIVAL AND BREEDING RATE BELOW IS MADE UP. ***
# They are placeholders so the model runs. Do not quote the results as
# findings about Boobooks. What IS worth learning is how the model works and
# what kind of answer it gives.
#
# HOW THE MODEL WORKS
# Each territory can hold one female and one male. Only a territory with
# both (a pair) breeds. Each year, in this order:
#
#   1. breed    every pair raises 0, 1, 2 or 3 young
#   2. survive  every owl lives or dies, by chance
#   3. settle   "floaters" (adult owls without a territory) move into
#               vacancies within reach
#   4. move     floaters that found nothing drift to another territory nearby
#
# We compare two futures over 25 years:
#
#   no change               survival stays as it is
#   more suburban deaths    survival falls where people live (cars, rat
#                           poison, and so on), more so in denser suburbs
#
# Because births, deaths and settling are matters of chance, one run proves
# little. We run the model many times and look at the average. Each run
# first lets the population settle for 100 years. Then the SAME population
# is followed twice, once into each future, so the two futures start level.
#
# Packages needed:  none beyond R itself
# Run it from this folder with:   Rscript 02_run_population_model.R   (a few minutes)
# Input:    results/territories.csv
# Outputs:  outputs/run_no_change.rds
#           outputs/run_more_suburban_deaths.rds

# Work in this script's folder, whether you started in the project folder
# (as RStudio does when you open the .Rproj file), in this folder, or in
# another step's folder.
step_folder <- "06_population_model"
if (dir.exists(step_folder)) setwd(step_folder) else
  if (dir.exists(file.path("..", step_folder))) setwd(file.path("..", step_folder))
if (basename(getwd()) != step_folder) {
  stop("Start R in the project folder, or in RStudio choose\n",
       "Session > Set Working Directory > To Source File Location.")
}

# ---- settings -----------------------------------------------------------------
# ALL MADE UP (see the top of this file). They were chosen only so that the
# population holds steady when nothing changes: a model whose starting
# point is already collapsing cannot tell you what a new threat would do.
adult_survival <- 0.90            # territory holders, per year
first_year_survival <- 0.45       # young in their first year
second_year_survival <- 0.75
floater_survival <- 0.90          # adults without a territory
young_per_pair <- c(0.40, 0.40, 0.18, 0.02)   # chance of 0, 1, 2, 3 young
age_at_first_breeding <- 2        # years
search_radius_km <- 8             # how far a floater looks for a vacancy
# In the "more suburban deaths" future every survival rate is multiplied by
# (1 - extra_deaths x suburban index). In the densest suburbs (index 1)
# adult survival falls from 0.90 to about 0.79.
extra_deaths <- 0.117

settle_years <- 100               # let the population settle before we start
years <- 25                       # years we then follow
runs <- 100                       # repeats
dir.create("outputs", showWarnings = FALSE)

territories <- read.csv("results/territories.csv")
n <- nrow(territories)
# distance from every territory to every other, in kilometres
distance <- as.matrix(dist(territories[, c("x", "y")] / 1000))
suburban <- territories$suburban
quality <- territories$habitat / max(territories$habitat)
# How strongly a place pulls a floater: nearer is stronger, and nothing
# beyond the search radius pulls at all.
pull <- ifelse(distance <= search_radius_km, exp(-distance / (search_radius_km / 2)), 0)
# For each territory (row), the running total of the chance of drifting to
# each other territory. Used in step 4 below.
drift <- t(apply(pull / rowSums(pull), 1, cumsum))

# One year in the life of the population.
#   state  a list: "holder" (who holds each territory) and the floaters
#   keep   for each territory, the share of normal survival that remains
#          (1 = normal; lower in suburbs when deaths are raised)
one_year <- function(state, keep) {
  holder <- state$holder          # 2 rows (female, male) x one column per territory
  f_sex <- state$f_sex            # the floaters: sex (1 or 2),
  f_age <- state$f_age            #   age,
  f_base <- state$f_base          #   and the territory they hang around

  # 1. breed
  pair <- holder[1, ] & holder[2, ]
  young <- ifelse(pair, sample(0:3, n, replace = TRUE, prob = young_per_pair), 0)
  born_at <- rep(seq_len(n), young)       # the territory each chick was born on

  # 2. survive
  holder <- holder & (matrix(runif(2 * n), 2) < adult_survival * rep(keep, each = 2))
  rate <- ifelse(f_age >= 2, floater_survival, second_year_survival)
  alive <- runif(length(f_sex)) < rate * keep[f_base]
  f_sex <- f_sex[alive]; f_age <- f_age[alive] + 1; f_base <- f_base[alive]
  born_at <- born_at[runif(length(born_at)) < first_year_survival * keep[born_at]]
  f_sex <- c(f_sex, sample(1:2, length(born_at), replace = TRUE))
  f_age <- c(f_age, rep(1, length(born_at)))
  f_base <- c(f_base, born_at)

  # 3. settle: vacancies beside a widowed bird fill first, then the better
  # habitat. A floater cannot tell that a suburb is dangerous, so suburban
  # vacancies attract owls as strongly as any other.
  settled <- rep(FALSE, length(f_sex))
  for (sex in sample(1:2)) {
    ready <- which(f_sex == sex & f_age >= age_at_first_breeding)
    vacant <- which(!holder[sex, ])
    if (length(ready) == 0 || length(vacant) == 0) next
    priority <- holder[3 - sex, vacant] * 10 + quality[vacant]
    vacant <- vacant[order(-priority)]
    base <- f_base[ready]
    free <- rep(TRUE, length(ready))
    for (v in vacant) {
      near <- which(free & distance[v, base] <= search_radius_km)
      if (length(near) == 0) next
      # nearer floaters are more likely to get there first
      winner <- near[sample.int(length(near), 1, prob = pull[v, base[near]])]
      free[winner] <- FALSE
      holder[sex, v] <- TRUE
      if (!any(free)) break
    }
    settled[ready[!free]] <- TRUE
  }
  f_sex <- f_sex[!settled]; f_age <- f_age[!settled]; f_base <- f_base[!settled]

  # 4. move: each floater left over drifts to a territory nearby
  # Each row of "drift" is a running total of the chances of moving to
  # territory 1, 2, 3, ... from where the floater is now, ending at 1. We
  # draw a random number between 0 and 1 and count how many of the running
  # totals it is above: that picks one territory, with the right chances.
  if (length(f_sex)) {
    f_base <- pmin(rowSums(drift[f_base, , drop = FALSE] < runif(length(f_sex))) + 1, n)
  }
  list(holder = holder, f_sex = f_sex, f_age = f_age, f_base = f_base)
}

# Follow one population for 25 years and note, at the start of each year:
#   totals   pairs, territories with any owl, adult floaters
#   holders  the number of owls (0, 1 or 2) holding each territory
follow <- function(state, keep) {
  totals <- matrix(NA, years + 1, 3)
  holders <- matrix(NA, years + 1, n)
  for (year in 0:years) {
    owls_here <- colSums(state$holder)
    totals[year + 1, ] <- c(sum(owls_here == 2), sum(owls_here > 0),
                            sum(state$f_age >= age_at_first_breeding))
    holders[year + 1, ] <- owls_here
    if (year < years) state <- one_year(state, keep)
  }
  list(totals = totals, holders = holders)
}

# ---- run it -------------------------------------------------------------------------
cat(n, "territories,", runs, "runs\n")
started <- Sys.time()
futures <- list(no_change = rep(1, n),                           # keep everything
                more_suburban_deaths = 1 - extra_deaths * suburban)
# results[[future]]$totals is [run, year, 3 totals]; $holders is [run, year, territory]
results <- lapply(futures, function(f) list(totals = array(NA, c(runs, years + 1, 3)),
                                            holders = array(NA, c(runs, years + 1, n))))
for (run in 1:runs) {
  set.seed(1000 * run + 7)        # so that anyone gets the same answer
  # start full, with no floaters, and let the population settle
  state <- list(holder = matrix(TRUE, 2, n), f_sex = integer(0), f_age = numeric(0),
                f_base = integer(0))
  for (year in 1:settle_years) state <- one_year(state, rep(1, n))
  # then follow the same population into each future
  for (future in names(futures)) {
    followed <- follow(state, futures[[future]])
    results[[future]]$totals[run, , ] <- followed$totals
    results[[future]]$holders[run, , ] <- followed$holders
  }
  if (run %% 10 == 0) cat("  run", run, "of", runs, "\n")
}
for (future in names(futures)) {
  saveRDS(results[[future]], sprintf("outputs/run_%s.rds", future))
  average <- apply(results[[future]]$totals, c(2, 3), mean)      # [year, 3 totals]
  cat(sprintf("%-22s pairs at year 0, 10, 20: %5.0f %5.0f %5.0f | floaters %4.0f %4.0f %4.0f\n",
              future, average[1, 1], average[11, 1], average[21, 1],
              average[1, 3], average[11, 3], average[21, 3]))
}
cat(sprintf("Took %.0f seconds\n", as.numeric(difftime(Sys.time(), started, units = "secs"))))
cat("Next:  Rscript 03_choose_monitoring_sites.R\n")
