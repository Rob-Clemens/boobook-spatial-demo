#!/usr/bin/env Rscript
# Step 4c. Fit the occupancy model.
#
# One model, three kinds of data (an "integrated" model):
#   - the OCCUPANCY part is shared: is a site occupied by Boobooks?
#   - each data source has its own DETECTION part, because a week of sound
#     recording, a bird survey and a chance public record are very
#     different ways of looking.
#
# Three versions, as in the Powerful Owl work:
#   A    occupancy explained by five ordinary map layers
#   B    A plus the AlphaEarth habitat map from step 3
#   Bs   B plus a spatial effect: nearby sites are allowed to be alike for
#        reasons the map layers do not capture
#
# Packages needed:  install.packages("spOccupancy")
# Run it with:
#     Rscript 03_fit_occupancy.R A
#     Rscript 03_fit_occupancy.R B
#     Rscript 03_fit_occupancy.R Bs
# An optional second number sets how long to run, e.g.
#     Rscript 03_fit_occupancy.R Bs 100000
# The default (30000) takes a few minutes and is enough to learn from.
# For results you would publish, run much longer and check the model has
# settled (see "Has the model settled?" below).
# In RStudio, Source fits version B with 30000 samples. For another version
# or a longer run, change "B" or 30000L in the two lines below that start
# "model <-" and "n_samples <-".
# Each run replaces that version's summary in results/. For Bs, the summary
# there is from our long run (300000 samples, three and a half hours).
# Inputs:   outputs/occupancy_sites.csv and the three outputs/visits_*.csv
#           tables (from step 4b; included)

library(spOccupancy)
# Work in this script's folder, whether you started in the project folder
# (as RStudio does when you open the .Rproj file), in this folder, or in
# another step's folder.
step_folder <- "04_occupancy_model"
if (dir.exists(step_folder)) setwd(step_folder) else
  if (dir.exists(file.path("..", step_folder))) setwd(file.path("..", step_folder))
if (basename(getwd()) != step_folder) {
  stop("Start R in the project folder, or in RStudio choose\n",
       "Session > Set Working Directory > To Source File Location.")
}

args <- commandArgs(trailingOnly = TRUE)
model <- if (length(args) >= 1) args[1] else "B"
n_samples <- if (length(args) >= 2) as.integer(args[2]) else 30000L
stopifnot(model %in% c("A", "B", "Bs"))
n_burn <- n_samples %/% 2          # throw away the first half ("burn-in")
n_thin <- max(1L, (n_samples - n_burn) %/% 1000L)   # keep 1,000 per chain
n_chains <- 3                      # three independent runs, to compare
max_weeks_per_cell <- 20           # so one busy cell cannot dominate
set.seed(2026)
dir.create("results", showWarnings = FALSE)

sites <- read.csv("outputs/occupancy_sites.csv")     # one row per site
is_recorder <- sites$kind == "recorder"

# ---- from a list of visits to the tables the model wants ----------------------
# spOccupancy wants, for each data source, a table with one ROW PER SITE and
# one COLUMN PER VISIT: 1 = detected, 0 = not detected, NA = no such visit.
# Anything that describes a visit (hours recorded, week of the year) goes in
# a table of the same shape. This helper builds them from a plain list of
# visits. "cap" keeps at most that many visits per site, chosen at random.
site_by_visit <- function(visits, describe_with, cap = Inf) {
  if (is.finite(cap)) {
    # shuffle each site's visits, number them 1, 2, 3, ... in that shuffled
    # order, and keep the ones numbered up to the cap
    visits$random <- runif(nrow(visits))
    visits <- visits[order(visits$site_key, visits$random), ]
    visits <- visits[ave(visits$random, visits$site_key, FUN = seq_along) <= cap, ]
  }
  # back in date order; number each site's visits 1, 2, 3, ... (its columns)
  visits <- visits[order(visits$site_key, visits$iso_year, visits$iso_week), ]
  visit_number <- ave(rep(1, nrow(visits)), visits$site_key, FUN = cumsum)
  visited <- unique(visits$site_key)              # the sites this source went to
  row <- match(visits$site_key, visited)
  tables <- list()
  for (column in c("boobook_detected", "iso_week", describe_with)) {
    table <- matrix(NA_real_, length(visited), max(visit_number))
    table[cbind(row, visit_number)] <- visits[[column]]
    tables[[column]] <- table
  }
  tables$site_rows <- match(visited, sites$site_key)   # their rows in "sites"
  tables
}
# sin and cos of the week let detection rise and fall smoothly through the
# year (owls call more in some seasons) and join up at New Year.
season <- function(week) list(sin_week = sin(2 * pi * week / 52),
                              cos_week = cos(2 * pi * week / 52))

# ---- data source 1: recorders ------------------------------------------------
rec <- site_by_visit(read.csv("outputs/visits_recorders.csv"), "effort_hours")
# More hours of recording in a week = more chance to catch a call.
log_hours <- log(pmax(rec$effort_hours, 0.1))
hours_centre <- mean(log_hours, na.rm = TRUE)
hours_spread <- sd(log_hours, na.rm = TRUE)
log_hours <- (log_hours - hours_centre) / hours_spread

# ---- data source 2: Birdata surveys -------------------------------------------
all_birdata <- read.csv("outputs/visits_birdata_surveys.csv")
bird <- site_by_visit(all_birdata, c("n_surveys", "day_share"), cap = max_weeks_per_cell)

# ---- data source 3: other public records ---------------------------------------
all_public <- read.csv("outputs/visits_public_records.csv")
pub <- site_by_visit(all_public, "n_records", cap = max_weeks_per_cell)

# ---- occupancy covariates (shared by all sources) ------------------------------
ordinary <- c("tree_cover_nearby_pct", "canopy_height_m", "ndvi",
              "remnant_cover_pct", "people_per_km2_log10")
occ_vars <- if (model == "A") ordinary else c(ordinary, "ae_suitability_logit")
# Put every covariate on the same scale (mean 0, spread 1) so their effects
# can be compared. Keep the centres and spreads: the map step needs them.
centre <- colMeans(sites[, occ_vars])
spread <- apply(sites[, occ_vars], 2, sd)
Z <- as.data.frame(scale(sites[, occ_vars], center = centre, scale = spread))
occ_formula <- as.formula(paste("~", paste(occ_vars, collapse = " + ")))

# ---- detection formulas, one per source -----------------------------------------
det_formulas <- list(
  ~ log_hours + sin_week + cos_week,                   # 1. recorders
  ~ log_surveys + day_share + sin_week + cos_week,     # 2. Birdata surveys
  ~ log_records + sin_week + cos_week)                 # 3. public records
data <- list(
  y = list(rec$boobook_detected, bird$boobook_detected, pub$boobook_detected),
  occ.covs = Z,
  det.covs = list(
    c(list(log_hours = log_hours), season(rec$iso_week)),
    c(list(log_surveys = log(bird$n_surveys), day_share = bird$day_share),
      season(bird$iso_week)),
    c(list(log_records = log(pub$n_records)), season(pub$iso_week))),
  # which rows of "sites" each source visited (a cell can be in sources 2 and 3)
  sites = list(rec$site_rows, bird$site_rows, pub$site_rows))

count <- function(source) sprintf("%d sites, %d visits, %d with a Boobook",
                                  nrow(source$boobook_detected),
                                  sum(!is.na(source$boobook_detected)),
                                  sum(source$boobook_detected, na.rm = TRUE))
cat("Model", model, "\n")
cat("  recorders:      ", count(rec), "\n")
cat("  Birdata surveys:", count(bird), "(of", nrow(all_birdata), "visits before the cap)\n")
cat("  public records: ", count(pub), "(of", nrow(all_public), "visits before the cap)\n")
cat("  sites in all:", nrow(sites), "| samples per chain:", n_samples, "\n")

# ---- fit -----------------------------------------------------------------
started <- Sys.time()
if (model == "Bs") {
  # The spatial model needs each site's position in metres. Sites that share
  # a 1 km cell are nudged apart by a few metres, because the method cannot
  # handle two sites at exactly the same spot.
  lat0 <- mean(sites$lat) * pi / 180
  coords <- cbind(sites$lon * 111320 * cos(lat0), sites$lat * 110540)
  same <- duplicated(round(coords))
  coords[same, ] <- coords[same, , drop = FALSE] +
    matrix(runif(2 * sum(same), -40, 40), ncol = 2)
  data$coords <- coords
  # What the settings mean:
  #   NNGP, n.neighbors   a shortcut that makes the spatial model fast enough
  #                       to fit: each site is tied to its 10 nearest
  #                       neighbours, not to every other site
  #   cov.model           how likeness fades with distance ("exponential":
  #                       quickly at first, then slowly)
  #   phi.unif            how far the likeness may reach. The reach is
  #                       3 / phi metres, so these two numbers allow any
  #                       reach from 2 km to 80 km
  #   sigma.sq.ig         a loose starting belief about how strong the
  #                       spatial effect is
  #   n.batch, batch.length   the samples are drawn in batches of 25, and
  #                       the method tunes itself between batches
  fit <- spIntPGOcc(occ_formula, det_formulas, data = data,
                    NNGP = TRUE, n.neighbors = 10, cov.model = "exponential",
                    priors = list(phi.unif = c(3 / 80000, 3 / 2000),
                                  sigma.sq.ig = c(2, 1)),
                    n.batch = n_samples %/% 25, batch.length = 25,
                    n.burn = n_burn, n.thin = n_thin, n.chains = n_chains,
                    verbose = FALSE)
} else {
  fit <- intPGOcc(occ_formula, det_formulas, data = data,
                  n.samples = n_samples, n.burn = n_burn, n.thin = n_thin,
                  n.chains = n_chains, verbose = FALSE)
}
minutes <- as.numeric(difftime(Sys.time(), started, units = "mins"))

# ---- has the model settled? ----------------------------------------------
# Rhat compares the three chains. Close to 1 (below about 1.1) means they
# agree. ESS (effective sample size) says how much independent information
# the samples hold; a few hundred or more is comfortable.
rhat <- max(c(fit$rhat$beta, unlist(fit$rhat$alpha), fit$rhat$theta))
ess <- min(c(fit$ESS$beta, unlist(fit$ESS$alpha), fit$ESS$theta))
# WAIC compares models fitted to the same data: lower is better.
waic <- waicOcc(fit)

# ---- what did it find? -----------------------------------------------------
beta <- fit$beta.samples                      # occupancy effects
effects <- data.frame(
  covariate = colnames(beta), mean = colMeans(beta),
  low = apply(beta, 2, quantile, 0.025), high = apply(beta, 2, quantile, 0.975))
z <- fit$z.samples                            # occupied or not, per sample and site
occupied_recorders <- rowSums(z[, is_recorder])
occupied_cells <- rowSums(z[, !is_recorder])
found <- function(source) source$site_rows[rowSums(source$boobook_detected, na.rm = TRUE) > 0]
# The detection effects come out in one long row: 4 numbers for the
# recorders, then 5 for the Birdata surveys, then 4 for the public records,
# in the order of the formulas above (the constant first).
alpha <- fit$alpha.samples
recorder_finds <- function(hours) plogis(alpha[, 1] + alpha[, 2] *
                                           (log(hours) - hours_centre) / hours_spread)
# "Not in daylight" is every survey not known to have started between 7 am
# and 5 pm: dusk, night, dawn, and surveys that give no start time.
night_survey_finds <- plogis(alpha[, 5])               # one survey, not in daylight
day_survey_finds <- plogis(alpha[, 5] + alpha[, 7])    # one survey, in daylight
public_record_finds <- plogis(alpha[, 10])             # a week with one record
show <- function(label, chance) cat(sprintf("  %-34s %.2f (%.2f to %.2f)\n", label, mean(chance),
                                            quantile(chance, 0.025), quantile(chance, 0.975)))

sink(file.path("results", paste0("occupancy_summary_", model, ".txt")))
cat("Southern Boobook occupancy, model", model, "\n")
cat("Samples per chain", n_samples, "| minutes", round(minutes, 1), "\n\n")
cat(sprintf("Has it settled?  largest Rhat %.3f (want below 1.1) | smallest ESS %.0f\n",
            rhat, ess))
cat(sprintf("WAIC (lower is better): %.1f  (recorders %.1f, Birdata surveys %.1f, public records %.1f)\n\n",
            sum(waic$WAIC), waic$WAIC[1], waic$WAIC[2], waic$WAIC[3]))
cat("Occupancy effects (per one spread of the covariate; an interval that\n")
cat("excludes 0 means a clear effect):\n")
print(format(effects, digits = 2), row.names = FALSE)
cat(sprintf("\nRecorder sites estimated occupied: %.0f of %d (95%% interval %.0f to %.0f); confirmed at %d\n",
            mean(occupied_recorders), sum(is_recorder), quantile(occupied_recorders, 0.025),
            quantile(occupied_recorders, 0.975), length(found(rec))))
cat(sprintf("Cells with surveys or records estimated occupied: %.0f of %d (%.0f to %.0f); Boobook recorded in %d\n",
            mean(occupied_cells), sum(!is_recorder), quantile(occupied_cells, 0.025),
            quantile(occupied_cells, 0.975), length(unique(c(found(bird), found(pub))))))
cat("\nAt an occupied site, the chance that one week finds a Boobook\n")
cat("(season averaged out):\n")
for (hours in c(10, 25, 50)) {
  show(sprintf("recorder, %d hours of recording", hours), recorder_finds(hours))
}
show("one Birdata survey not in daylight", night_survey_finds)
show("one Birdata survey in daylight", day_survey_finds)
show("a week with one public record", public_record_finds)
sink()
cat(readLines(file.path("results", paste0("occupancy_summary_", model, ".txt"))),
    sep = "\n")

# ---- save ----------------------------------------------------------------
write.csv(data.frame(sites[, c("site_key", "kind")],
                     occupancy_mean = colMeans(fit$psi.samples),
                     occupancy_sd = apply(fit$psi.samples, 2, sd),
                     occupied_share = colMeans(z)),
          file.path("outputs", paste0("site_occupancy_", model, ".csv")),
          row.names = FALSE)
saveRDS(list(fit = fit, model = model, occ_vars = occ_vars, centre = centre,
             spread = spread, sites = sites),
        file.path("outputs", paste0("fit_", model, ".rds")))
row <- data.frame(model = model, samples = n_samples,
                  waic = round(sum(waic$WAIC), 1),
                  largest_rhat = round(rhat, 3), smallest_ess = round(ess),
                  recorder_sites_occupied = round(mean(occupied_recorders), 1),
                  minutes = round(minutes, 1))
table_file <- file.path("results", "occupancy_models.csv")
if (file.exists(table_file)) {
  old <- read.csv(table_file)
  row <- rbind(old[old$model != model, ], row)
}
write.csv(row[order(row$model), ], table_file, row.names = FALSE)
cat("\nDone. Next:  Rscript 04_map_occupancy.R", model, "\n")
