#!/usr/bin/env Rscript
# Step 3d. Fit habitat models and test them fairly.
#
# Two questions are answered here.
#
#   1. WHICH RECORDS?  Train on every place a Boobook was recorded, or only
#      on the "breeding-season places" from step 3c?
#   2. WHICH METHOD?   A linear classifier (logistic regression with an
#      elastic-net penalty) or MaxEnt, the method most ecologists know?
#
# All the models use the same 129 variables:
#   64 AlphaEarth numbers for the latest year, 64 for the mean over years
#   (both at 10 m), plus survey effort.
#
# HOW THE TEST IS MADE FAIR
# 1. Spatial blocks. Nearby places look alike. If we train on a point and
#    test on its neighbour 100 m away, the model looks brilliant without
#    having learned anything that carries to new country. So we cut the map
#    into blocks of 0.1 degree (about 10 km), and always test on whole
#    blocks the model has never seen.
# 2. We score the MAP, not the full model. The map in step 05 is drawn with
#    survey effort held at its average, so that it shows habitat and not
#    birdwatchers. We test the model the same way. A model can score well
#    just by knowing where people go, and that is not what we want to know.
#
# The score is the AUC: 0.5 is a coin toss, 1.0 is perfect.
#
# Packages needed:  install.packages(c("terra", "glmnet", "maxnet", "jsonlite"))
# Run it with:      Rscript 04_fit_habitat_models.R      (about 10 minutes)
#   To use another table of points, name it, for example the 1 km one from
#   step 01b:  Rscript 04_fit_habitat_models.R outputs/training_table_1km.csv
#   (in RStudio, change "outputs/training_table.csv" in the "table_file <-"
#   line below). Take care: that REPLACES the fitted models in results/,
#   which scripts 05 and 06 and steps 4 to 6 build on.
# Inputs:   outputs/training_table.csv        (points with embeddings; included)
#           outputs/breeding_places.csv
#           ../data/effort_bird_records_1km.tif
# Outputs:  results/model_comparison.csv
#           results/linear_model_<set>.json    (the fitted linear models)
#           figures/model_comparison.png

library(terra)      # maps
library(glmnet)     # penalised regression (the linear classifier)
library(maxnet)     # MaxEnt
library(jsonlite)   # writes the fitted model as a small text file
# Work in this script's folder, whether you started in the project folder
# (as RStudio does when you open the .Rproj file), in this folder, or in
# another step's folder.
step_folder <- "03_habitat_model"
if (dir.exists(step_folder)) setwd(step_folder) else
  if (dir.exists(file.path("..", step_folder))) setwd(file.path("..", step_folder))
if (basename(getwd()) != step_folder) {
  stop("Start R in the project folder, or in RStudio choose\n",
       "Session > Set Working Directory > To Source File Location.")
}

# ---- settings -----------------------------------------------------------------
block_degrees <- 0.1     # size of the spatial blocks (about 10 km)
n_folds <- 5             # test on a fifth of the blocks at a time
set.seed(42)
dir.create("results", showWarnings = FALSE)
dir.create("figures", showWarnings = FALSE)

# ---- the table ------------------------------------------------------------------
arguments <- commandArgs(trailingOnly = TRUE)
table_file <- if (length(arguments)) arguments[1] else "outputs/training_table.csv"
cat("Training table:", table_file, "\n")
points <- read.csv(table_file)

# Add survey effort: read the effort map at every point. We use the
# logarithm because the difference between 1 and 10 records matters far more
# than the difference between 1,001 and 1,010.
effort <- rast("../data/effort_bird_records_1km.tif")
on_grid <- project(vect(points, geom = c("lon", "lat"), crs = "EPSG:4326"), crs(effort))
records_nearby <- extract(effort, on_grid)[, 2]
records_nearby[is.na(records_nearby)] <- 0
points$effort_log <- log1p(records_nearby)             # log1p(x) is log(1 + x)

variables <- grep("^(latest_|mean_|effort_)", names(points), value = TRUE)

# The spatial block each point belongs to, e.g. "1529_-275".
points$block <- paste(floor(points$lon / block_degrees),
                      floor(points$lat / block_degrees), sep = "_")

# Which presence points are breeding-season places?
places <- read.csv("outputs/breeding_places.csv")
as_key <- function(lon, lat) sprintf("%.6f_%.6f", lon, lat)
points$breeding_place <- as_key(points$lon, points$lat) %in% as_key(places$lon, places$lat)

record_sets <- list(
  "All records" = points,
  "Breeding-season places" = points[points$pa == 0 | points$breeding_place, ])

# ---- three helpers ----------------------------------------------------------------
# The AUC answers: if I pick one presence point and one background point at
# random, how often does the model give the presence point the higher score?
auc <- function(truth, score) {
  position <- rank(score)                 # 1 = lowest score
  n_presence <- sum(truth == 1)
  n_background <- sum(truth == 0)
  (sum(position[truth == 1]) - n_presence * (n_presence + 1) / 2) /
    (n_presence * n_background)
}

# Deal the blocks into folds like a pack of cards. Blocks with the most
# presence points are dealt first, so every fold gets its share of them.
deal_into_folds <- function(block, pa) {
  presences_in_block <- tapply(pa, block, sum)
  shuffled <- sample(names(presences_in_block))
  dealing_order <- shuffled[order(presences_in_block[shuffled], decreasing = TRUE)]
  fold_of_block <- setNames(rep_len(1:n_folds, length(dealing_order)), dealing_order)
  unname(fold_of_block[block])
}

# The same points, but with survey effort set to one value everywhere. This
# is how the map is drawn, so it is how the map should be tested.
effort_held_constant <- function(data, value) {
  data[, "effort_log"] <- value
  data
}

# ---- the linear classifier ----------------------------------------------------------
# Logistic regression with an elastic-net penalty. The penalty shrinks
# unhelpful variables towards zero, which stops 129 variables from simply
# memorising the training points. Two settings control it:
#   strength ("lambda" in glmnet)  how hard the penalty pushes
#   mix      ("alpha" in glmnet)   0 shrinks all weights a little,
#                                   1 sets the weakest ones to exactly zero
# We try three mixes and about a hundred strengths, and keep the pair whose
# MAP scores best on the held-out blocks.
mixes <- c(0.2, 0.5, 0.8)

fit_linear <- function(X, y, fold) {
  # Presences are heavily outnumbered. These weights make the two classes
  # count equally, so the model cannot do well by ignoring the presences.
  weight <- ifelse(y == 1, length(y) / (2 * sum(y == 1)), length(y) / (2 * sum(y == 0)))
  best <- list(map_auc = -Inf)
  for (mix in mixes) {
    # Fit on all the data first. This also sets the list of strengths to try.
    # (glmnet puts every variable on the same footing before fitting, and
    # hands the weights back on the original scale.)
    on_all_data <- glmnet(X, y, family = "binomial", alpha = mix, weights = weight)
    strengths <- on_all_data$lambda
    # Now the test: hold out one fold, train on the rest, score the held-out
    # fold. One row per fold, one column per strength.
    map_auc <- full_auc <- matrix(NA, n_folds, length(strengths))
    for (k in 1:n_folds) {
      held_out <- fold == k
      trained <- glmnet(X[!held_out, ], y[!held_out], family = "binomial", alpha = mix,
                        weights = weight[!held_out], lambda = strengths)
      as_mapped <- effort_held_constant(X[held_out, ], mean(X[!held_out, "effort_log"]))
      map_auc[k, ] <- apply(predict(trained, as_mapped, s = strengths), 2,
                            function(score) auc(y[held_out], score))
      full_auc[k, ] <- apply(predict(trained, X[held_out, ], s = strengths), 2,
                             function(score) auc(y[held_out], score))
    }
    top <- which.max(colMeans(map_auc))
    if (mean(map_auc[, top]) > best$map_auc) {
      best <- list(map_auc = mean(map_auc[, top]), map_folds = map_auc[, top],
                   full_folds = full_auc[, top], mix = mix,
                   strength = strengths[top], model = on_all_data)
    }
  }
  best
}

# ---- MaxEnt -------------------------------------------------------------------------
# Two common settings. "classes" are the shapes of response it may use
# (l = linear, q = quadratic, h = hinge); "regmult" is its penalty
# (higher = smoother).
maxent_settings <- list(
  "MaxEnt (linear, quadratic, hinge)" = list(classes = "lqh", regmult = 1.5),
  "MaxEnt (linear, quadratic), smoother" = list(classes = "lq", regmult = 3))

# Returns two rows of scores, one column per fold.
test_maxent <- function(data, y, fold, classes, regmult) {
  vapply(1:n_folds, function(k) {
    held_out <- fold == k
    shapes <- maxnet.formula(y[!held_out], data[!held_out, ], classes = classes)
    trained <- maxnet(y[!held_out], data[!held_out, ], f = shapes, regmult = regmult)
    as_mapped <- effort_held_constant(data[held_out, ], mean(data$effort_log[!held_out]))
    c(map = auc(y[held_out], predict(trained, as_mapped, type = "cloglog")),
      full = auc(y[held_out], predict(trained, data[held_out, ], type = "cloglog")))
  }, numeric(2))
}

# ---- fit and test ---------------------------------------------------------------------
results <- data.frame()
add_result <- function(results, set_name, method, map_folds, full_folds, started) {
  rbind(results, data.frame(
    records = set_name, method = method,
    map_auc_mean = round(mean(map_folds), 3), map_auc_sd = round(sd(map_folds), 3),
    with_effort_auc_mean = round(mean(full_folds), 3),
    map_auc_folds = paste(sprintf("%.3f", map_folds), collapse = " "),
    seconds = round(as.numeric(difftime(Sys.time(), started, units = "secs")))))
}
say <- function(results) {
  row <- results[nrow(results), ]
  cat(sprintf("  %-38s map AUC %.3f (folds %s); with effort %.3f\n", row$method,
              row$map_auc_mean, row$map_auc_folds, row$with_effort_auc_mean))
}

for (set_name in names(record_sets)) {
  data <- record_sets[[set_name]]
  X <- as.matrix(data[, variables])
  y <- data$pa
  fold <- deal_into_folds(data$block, y)       # the same folds for every method
  cat(sprintf("\n%s: %d presence points, %d background points, %d blocks (%d with a presence)\n",
              set_name, sum(y == 1), sum(y == 0), length(unique(data$block)),
              length(unique(data$block[y == 1]))))
  cat("  presence points in each fold:", tapply(y, fold, sum), "\n")

  # --- a yardstick: survey effort ALONE, with no model at all. How well can
  # you tell presence points from background points just by knowing how many
  # bird records are nearby?
  effort_alone <- vapply(1:n_folds, function(k) auc(y[fold == k], data$effort_log[fold == k]),
                         numeric(1))
  results <- rbind(results, data.frame(
    records = set_name, method = "Survey effort alone (no model)",
    map_auc_mean = NA, map_auc_sd = NA, with_effort_auc_mean = round(mean(effort_alone), 3),
    map_auc_folds = "", seconds = 0))
  cat(sprintf("  Survey effort alone, no model: AUC %.3f\n", mean(effort_alone)))

  # --- linear classifier
  started <- Sys.time()
  linear <- fit_linear(X, y, fold)
  results <- add_result(results, set_name, "Linear classifier", linear$map_folds,
                        linear$full_folds, started)
  say(results)
  # Save the fitted model so step 05 can draw the map. A linear model is
  # just a list of weights, so it fits in a small text file.
  weights <- as.matrix(coef(linear$model, s = linear$strength))[, 1]
  cat(sprintf("    best mix %.1f, strength %.4f; variables the penalty kept: %d of %d\n",
              linear$mix, linear$strength, sum(weights[-1] != 0), length(variables)))
  key <- gsub("[ -]", "_", tolower(set_name))
  write_json(list(
    records = set_name, variables = variables,
    weights = unname(weights[variables]),           # one weight per variable
    constant = unname(weights["(Intercept)"]),
    effort_log_training_mean = mean(data$effort_log),
    presences = sum(y == 1), background = sum(y == 0),
    map_auc_mean = linear$map_auc,
    penalty_mix = linear$mix, penalty_strength = linear$strength),
    file.path("results", paste0("linear_model_", key, ".json")),
    auto_unbox = TRUE, digits = NA, pretty = TRUE)

  # --- MaxEnt, on exactly the same folds
  for (method in names(maxent_settings)) {
    started <- Sys.time()
    setting <- maxent_settings[[method]]
    scores <- test_maxent(data[, variables], y, fold, setting$classes, setting$regmult)
    results <- add_result(results, set_name, method, scores["map", ], scores["full", ], started)
    say(results)
  }
}
write.csv(results, "results/model_comparison.csv", row.names = FALSE, na = "")
cat("\n")
print(results[, c("records", "method", "map_auc_mean", "map_auc_sd", "with_effort_auc_mean")],
      row.names = FALSE)

# ---- picture ----------------------------------------------------------------------------
# One symbol per test fold, a bar for the mean. Shapes differ as well as
# shades, so the picture also works in black and white.
models <- results[!is.na(results$map_auc_mean), ]
methods <- unique(models$method)
shades <- c("#111111", "#666666", "#aaaaaa")
shapes <- c(21, 22, 24)                       # circle, square, triangle
means <- sapply(names(record_sets), function(s) models$map_auc_mean[models$records == s])
png("figures/model_comparison.png", width = 1200, height = 780, res = 150)
par(mar = c(8, 5, 3, 1))
bar_x <- barplot(means, beside = TRUE, ylim = c(0.45, 1), xpd = FALSE,
                 col = adjustcolor(shades, 0.35), border = NA,
                 ylab = "AUC of the map on blocks\nthe model has never seen",
                 main = paste0("Bars: mean of five test folds. Symbols: each fold.\n",
                               "Thick line: survey effort alone, with no model."),
                 cex.main = 0.75, cex.names = 0.9)
for (j in seq_along(record_sets)) {
  for (k in seq_along(methods)) {
    row <- models[models$records == names(record_sets)[j] & models$method == methods[k], ]
    each_fold <- as.numeric(strsplit(row$map_auc_folds, " ")[[1]])
    points(rep(bar_x[k, j], length(each_fold)), each_fold, pch = shapes[k], bg = shades[k])
  }
  yardstick <- results$with_effort_auc_mean[results$records == names(record_sets)[j] &
                                              is.na(results$map_auc_mean)]
  segments(min(bar_x[, j]) - 0.5, yardstick, max(bar_x[, j]) + 0.5, yardstick, lwd = 3)
}
abline(h = 0.5, lty = 3)
text(max(bar_x) + 0.5, 0.515, "coin toss", adj = 1, cex = 0.7)
box()
legend(x = par("usr")[1], y = 0.37, legend = methods, pch = shapes, pt.bg = shades,
       pt.cex = 1.2, bty = "n", cex = 0.8, xpd = TRUE)   # xpd: draw below the plot
dev.off()
cat("Picture saved in figures/\n")
