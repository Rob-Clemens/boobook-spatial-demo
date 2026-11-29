#!/usr/bin/env Rscript
# Step 4c. Fit the occupancy model.
#
# One model, two kinds of data ("integrated" model):
#   - the OCCUPANCY part is shared: is a 1 km cell occupied by Boobooks?
#   - each data source has its own DETECTION part, because a week of sound
#     recording and a public record are very different ways of looking.
#
# Three versions, as in the Powerful Owl work:
#   A    occupancy explained by five ordinary map layers
#   B    A plus the AlphaEarth habitat map from step 3
#   Bs   B plus a spatial effect: nearby cells are allowed to be alike for
#        reasons the map layers do not capture
#
# Packages needed:  install.packages("spOccupancy")
# Run it from this folder with:
#     Rscript fit_occupancy.R A
#     Rscript fit_occupancy.R B
#     Rscript fit_occupancy.R Bs
# An optional second number sets how long to run, e.g.
#     Rscript fit_occupancy.R Bs 100000
# The default (30000) takes a few minutes and is enough to learn from.
# For results you would publish, run much longer and check the model has
# settled (see "Has the model settled?" below).

library(spOccupancy)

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

sites <- read.csv("outputs/occupancy_sites.csv")
rec_sites <- sites[sites$source == "recorder", ]
svy_sites <- sites[sites$source == "night_survey", ]
sites <- rbind(rec_sites, svy_sites)           # recorders first, then cells
n1 <- nrow(rec_sites); n2 <- nrow(svy_sites)

# ---- data source 1: recorders ------------------------------------------
# Build a table with one row per site and one column per week surveyed.
# y1 holds 1 (detected), 0 (not detected) or NA (not surveyed).
rec <- read.csv("outputs/recorder_cell_weeks.csv")
rec <- rec[rec$site_key %in% rec_sites$site_key, ]
rec <- rec[order(rec$site_key, rec$iso_year, rec$iso_week), ]
rec$visit <- ave(rep(1, nrow(rec)), rec$site_key, FUN = cumsum)
row1 <- match(rec$site_key, rec_sites$site_key)
y1 <- matrix(NA_real_, n1, max(rec$visit)); hours <- y1; week1 <- y1
y1[cbind(row1, rec$visit)] <- rec$boobook_detected
hours[cbind(row1, rec$visit)] <- rec$effort_hours
week1[cbind(row1, rec$visit)] <- rec$iso_week
# More hours of recording in a week = more chance to catch a call.
log_hours <- log(pmax(hours, 0.1))
hours_centre <- mean(log_hours, na.rm = TRUE)
hours_spread <- sd(log_hours, na.rm = TRUE)
log_hours <- (log_hours - hours_centre) / hours_spread

# ---- data source 2: night surveys from public records -------------------
svy <- read.csv("outputs/night_survey_cell_weeks.csv")
svy$site_key <- paste0("cell_", svy$cell)
svy <- svy[svy$site_key %in% svy_sites$site_key, ]
# A few cells have a hundred weeks of records. Keep a random 20 at most.
svy$random <- runif(nrow(svy))
svy <- svy[order(svy$site_key, svy$random), ]
svy$rank <- ave(svy$random, svy$site_key, FUN = seq_along)
n_before <- nrow(svy)
svy <- svy[svy$rank <= max_weeks_per_cell, ]
svy <- svy[order(svy$site_key, svy$iso_year, svy$iso_week), ]
svy$visit <- ave(rep(1, nrow(svy)), svy$site_key, FUN = cumsum)
row2 <- match(svy$site_key, svy_sites$site_key)
y2 <- matrix(NA_real_, n2, max(svy$visit)); n_rec <- y2; week2 <- y2
y2[cbind(row2, svy$visit)] <- svy$boobook_detected
n_rec[cbind(row2, svy$visit)] <- svy$n_records
week2[cbind(row2, svy$visit)] <- svy$iso_week

# ---- occupancy covariates (shared by both sources) ----------------------
ordinary <- c("tree_cover_nearby_pct", "canopy_height_m", "ndvi",
              "remnant_cover_pct", "people_per_km2_log10")
occ_vars <- if (model == "A") ordinary else c(ordinary, "ae_suitability_logit")
# Put every covariate on the same scale (mean 0, spread 1) so their effects
# can be compared. Keep the centres and spreads: the map step needs them.
centre <- colMeans(sites[, occ_vars])
spread <- apply(sites[, occ_vars], 2, sd)
Z <- as.data.frame(scale(sites[, occ_vars], center = centre, scale = spread))
occ_formula <- as.formula(paste("~", paste(occ_vars, collapse = " + ")))

# ---- detection formulas, one per source ---------------------------------
# sin and cos of the week let detection rise and fall smoothly through the
# year (owls call more in some seasons) and join up at New Year.
det_formulas <- list(~ log_hours + sin_week + cos_week,       # recorders
                     ~ log_records + sin_week + cos_week)     # night surveys
data <- list(
  y = list(y1, y2),
  occ.covs = Z,
  det.covs = list(
    list(log_hours = log_hours,
         sin_week = sin(2 * pi * week1 / 52), cos_week = cos(2 * pi * week1 / 52)),
    list(log_records = log(n_rec),
         sin_week = sin(2 * pi * week2 / 52), cos_week = cos(2 * pi * week2 / 52))),
  sites = list(1:n1, (n1 + 1):(n1 + n2)))    # which rows belong to which source

cat("Model", model, "\n")
cat("  recorders:    ", n1, "sites,", sum(!is.na(y1)), "site-weeks,",
    sum(y1, na.rm = TRUE), "with a Boobook\n")
cat("  night surveys:", n2, "cells,", sum(!is.na(y2)), "cell-weeks (of",
    n_before, "before the cap),", sum(y2, na.rm = TRUE), "with a Boobook\n")
cat("  samples per chain:", n_samples, "\n")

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
  fit <- spIntPGOcc(occ_formula, det_formulas, data = data,
                    NNGP = TRUE, n.neighbors = 10, cov.model = "exponential",
                    # how far the spatial effect may reach: 2 km to 80 km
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
z <- fit$z.samples                            # occupied or not, per sample
occupied1 <- rowSums(z[, 1:n1]); occupied2 <- rowSums(z[, (n1 + 1):(n1 + n2)])
alpha <- fit$alpha.samples                    # detection effects
detect <- function(h) plogis(alpha[, 1] + alpha[, 2] *
                               (log(h) - hours_centre) / hours_spread)

sink(file.path("results", paste0("occupancy_summary_", model, ".txt")))
cat("Southern Boobook occupancy, model", model, "\n")
cat("Samples per chain", n_samples, "| minutes", round(minutes, 1), "\n\n")
cat(sprintf("Has it settled?  largest Rhat %.3f (want below 1.1) | smallest ESS %.0f\n",
            rhat, ess))
cat(sprintf("WAIC (lower is better): %.1f  (recorders %.1f, night surveys %.1f)\n\n",
            sum(waic$WAIC), waic$WAIC[1], waic$WAIC[2]))
cat("Occupancy effects (per one spread of the covariate; an interval that\n")
cat("excludes 0 means a clear effect):\n")
print(format(effects, digits = 2), row.names = FALSE)
cat(sprintf("\nRecorder sites estimated occupied: %.0f of %d (95%% interval %.0f to %.0f); confirmed at %d\n",
            mean(occupied1), n1, quantile(occupied1, 0.025),
            quantile(occupied1, 0.975), sum(rowSums(y1, na.rm = TRUE) > 0)))
cat(sprintf("Night-survey cells estimated occupied: %.0f of %d (%.0f to %.0f); recorded in %d\n",
            mean(occupied2), n2, quantile(occupied2, 0.025),
            quantile(occupied2, 0.975), sum(rowSums(y2, na.rm = TRUE) > 0)))
cat("\nChance a recorder confirms a Boobook in a week at an occupied site:\n")
for (h in c(10, 25, 50)) {
  cat(sprintf("  %2d hours of recording: %.2f (%.2f to %.2f)\n", h,
              mean(detect(h)), quantile(detect(h), 0.025),
              quantile(detect(h), 0.975)))
}
sink()
cat(readLines(file.path("results", paste0("occupancy_summary_", model, ".txt"))),
    sep = "\n")

# ---- save ----------------------------------------------------------------
write.csv(data.frame(sites[, c("site_key", "source")],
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
                  recorder_sites_occupied = round(mean(occupied1), 1),
                  minutes = round(minutes, 1))
table_file <- file.path("results", "occupancy_models.csv")
if (file.exists(table_file)) {
  old <- read.csv(table_file)
  row <- rbind(old[old$model != model, ], row)
}
write.csv(row[order(row$model), ], table_file, row.names = FALSE)
cat("\nDone. Next:  Rscript map_occupancy.R", model, "\n")
