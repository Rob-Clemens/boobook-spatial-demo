#!/usr/bin/env Rscript
# Step 6c. Read the model's answer, and choose where to watch.
#
# *** BUILT ON MADE-UP RATES (see 02_run_population_model.R). ***
# The pattern is the lesson, not the numbers.
#
# Two things come out of the population model.
#
# 1. WHAT WOULD A DECLINE LOOK LIKE?
#    We compare the "more suburban deaths" future with the "no change"
#    future, for three things you could count in the field:
#      - territories with a PAIR
#      - territories with ANY owl (a pair or a single bird)
#      - FLOATERS, the adults waiting for a territory
#    Watch the order in which they fall.
#
# 2. WHERE SHOULD WE WATCH?
#    Territories differ in how soon they lose their pair. We pick three kinds:
#      early warning    a quarter or more of pairs lost within 10 years
#      stronghold       a tenth or less lost after 20 years (a reference, to
#                       tell local change from change everywhere)
#      slower decline   everything in between
#
# A fair check: we choose the sites using HALF of the model runs, and then
# look at what those sites do in the OTHER half. Choosing and checking on
# the same runs would flatter the choice.
#
# Packages needed:  none beyond R itself
# Run it from this folder with:   Rscript 03_choose_monitoring_sites.R
# Outputs:  results/monitoring_sites.csv
#           figures/what_a_decline_looks_like.png
#           figures/monitoring_sites.png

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
how_many <- c("early warning" = 15, "slower decline" = 8, "stronghold" = 7)
min_spacing_km <- 3
dir.create("figures", showWarnings = FALSE)

territories <- read.csv("results/territories.csv")
same <- readRDS("outputs/run_no_change.rds")              # totals and holders, see step 6b
more <- readRDS("outputs/run_more_suburban_deaths.rds")
n_runs <- dim(same$totals)[1]
years <- 0:(dim(same$totals)[2] - 1)

# The first year a series is at or below a level (NA if it never is).
first_year_below <- function(series, level) {
  below <- which(series <= level)
  if (length(below)) years[below[1]] else NA
}
# The same answer in words, for printing.
in_words <- function(year) if (is.na(year)) "not within 25 years" else paste("year", year)

# ===== 1. the decline =============================================================
# The "more suburban deaths" future as a percent of "no change", year by year.
average <- function(future) apply(future$totals, c(2, 3), mean)   # [year, 3 totals]
relative <- 100 * average(more) / average(same)
pairs <- relative[, 1]; any_owl <- relative[, 2]; floaters <- relative[, 3]

cat("Compared with no change:\n")
for (name in c("pairs", "any_owl", "floaters")) {
  series <- get(name)
  cat(sprintf("  %-10s after 10 years %3.0f%%, after 20 years %3.0f%%; 20%% down: %s\n",
              name, series[11], series[21], in_words(first_year_below(series, 80))))
}

png("figures/what_a_decline_looks_like.png", width = 975, height = 570, res = 150)
par(mar = c(4, 4, 2, 1))
# line styles differ as well as shades, so the chart works in black and white
plot(years, any_owl, type = "l", lwd = 3, lty = 1, col = "black", ylim = c(0, 105),
     xlab = "Years after suburban deaths rise", ylab = "Percent of the no-change level",
     main = "What a decline would look like (made-up rates)", cex.main = 0.85,
     xaxs = "i", yaxs = "i")
lines(years, pairs, lwd = 3, lty = 2, col = "#555555")
lines(years, floaters, lwd = 3, lty = 3, col = "#999999")
abline(h = 80, lwd = 0.6)
text(5.5, 76, "20% down", adj = 0, cex = 0.7)
legend("bottomleft", bty = "n", cex = 0.7, lwd = 3, lty = 1:3, seg.len = 4,
       col = c("black", "#555555", "#999999"),
       legend = c("territories with any owl", "territories with a pair",
                  "floaters (waiting for a territory)"))
dev.off()

# ===== 2. where to watch ============================================================
# "holders" is the number of owls on each territory: 2 means a pair.
choose_runs <- 1:(n_runs %/% 2)
check_runs <- (n_runs %/% 2 + 1):n_runs

# For each year (row) and territory (column): the share of runs with a pair.
pair_chance <- function(future, which_runs) colMeans(future$holders[which_runs, , ] == 2)

p_same <- pair_chance(same, choose_runs)
p_more <- pair_chance(more, choose_runs)
lost10 <- 1 - p_more[11, ] / pmax(p_same[11, ], 1e-9)     # share of pairs lost by year 10
lost20 <- 1 - p_more[21, ] / pmax(p_same[21, ], 1e-9)
soonest <- colMeans(p_same[2:11, ] - p_more[2:11, ])      # pairs lost, years 1 to 10

kind <- ifelse(lost10 >= 0.25, "early warning",
               ifelse(lost20 <= 0.10, "stronghold", "slower decline"))
cat(sprintf("\nOf %d territories: early warning %d, slower decline %d, stronghold %d\n",
            nrow(territories), sum(kind == "early warning"), sum(kind == "slower decline"),
            sum(kind == "stronghold")))

xy <- as.matrix(territories[, c("x", "y")]) / 1000        # kilometres
chosen <- integer(0)                                      # the territories picked so far
# Take the best-scoring territories of one kind that are not too close to
# any site already chosen.
take <- function(chosen, wanted_kind, score) {
  got <- 0
  for (i in order(-score)) {
    if (got == how_many[[wanted_kind]]) break
    if (kind[i] != wanted_kind) next
    spacing <- sqrt((xy[chosen, 1] - xy[i, 1])^2 + (xy[chosen, 2] - xy[i, 2])^2)
    if (all(spacing >= min_spacing_km)) {
      chosen <- c(chosen, i)
      got <- got + 1
    }
  }
  chosen
}
chosen <- take(chosen, "early warning", soonest)
chosen <- take(chosen, "slower decline", soonest)
chosen <- take(chosen, "stronghold", -lost20)
sites <- data.frame(kind = kind[chosen], territory = chosen,
                    x = territories$x[chosen], y = territories$y[chosen],
                    lon = territories$lon[chosen], lat = territories$lat[chosen],
                    suburban = territories$suburban[chosen],
                    pairs_lost_10y = round(lost10[chosen], 2),
                    pairs_lost_20y = round(lost20[chosen], 2))
write.csv(sites, "results/monitoring_sites.csv", row.names = FALSE)
print(aggregate(cbind(suburban, pairs_lost_10y, pairs_lost_20y) ~ kind, data = sites,
                FUN = function(v) round(mean(v), 2)), row.names = FALSE)

# ---- the fair check: what do the chosen sites show in the OTHER runs? ---------------
q_same <- pair_chance(same, check_runs)
q_more <- pair_chance(more, check_runs)
pairs_left <- function(members) {
  100 * rowSums(q_more[, members, drop = FALSE]) / rowSums(q_same[, members, drop = FALSE])
}
curves <- list(
  "early-warning sites" = pairs_left(sites$territory[sites$kind == "early warning"]),
  "whole region" = pairs_left(seq_len(nrow(territories))),
  "stronghold sites" = pairs_left(sites$territory[sites$kind == "stronghold"]))
cat("\nChecked on the other half of the runs. When are pairs 20% down?\n")
for (name in names(curves)) {
  cat(sprintf("  %-20s %s\n", name, in_words(first_year_below(curves[[name]], 80))))
}
cat("  (territories with any owl:", in_words(first_year_below(any_owl, 80)), ")\n")

# ---- picture --------------------------------------------------------------------------
# Left: every territory, lighter = more pairs lost in 10 years, with the
# chosen sites on top. Right: what the chosen sites would show.
ramp <- colorRampPalette(c("#5a2a0a", "#8c2d04", "#ec7014", "#fec44f", "#fff7bc"))(50)
shade <- ramp[1 + round(49 * pmin(pmax(lost10, 0), 0.5) / 0.5)]
marks <- list("early warning" = list(pch = 21, bg = "white", col = "black"),
              "slower decline" = list(pch = 23, bg = "#8f9aa6", col = "black"),
              "stronghold" = list(pch = 24, bg = "black", col = "white"))
png("figures/monitoring_sites.png", width = 1650, height = 840, res = 150)
layout(matrix(1:2, 1), widths = c(1, 1.15))
par(mar = c(1, 1, 3, 1))
plot(territories$x, territories$y, type = "n", asp = 1, axes = FALSE, xlab = "", ylab = "",
     main = "Each dot is a territory: share of pairs lost in 10 years", cex.main = 0.8)
edge <- par("usr")
rect(edge[1], edge[3], edge[2], edge[4], col = "#19212b", border = NA)
points(territories$x, territories$y, pch = 16, cex = 0.7, col = shade)
for (name in names(marks)) {
  part <- sites[sites$kind == name, ]
  points(part$x, part$y, pch = marks[[name]]$pch, bg = marks[[name]]$bg,
         col = marks[[name]]$col, cex = 1.5, lwd = 1.5)
}
legend("bottomleft", cex = 0.7, bg = "#566b82", box.col = NA, text.col = "white",
       pch = sapply(marks, `[[`, "pch"), pt.bg = sapply(marks, `[[`, "bg"),
       col = sapply(marks, `[[`, "col"), pt.cex = 1.2,
       legend = sprintf("%s (%d)", names(marks), table(sites$kind)[names(marks)]))
legend("topright", cex = 0.7, bg = "#566b82", box.col = NA, text.col = "white",
       pch = 15, pt.cex = 1.4, col = ramp[c(1, 25, 50)],
       legend = c("none lost", "a quarter", "half or more"))
par(mar = c(4.5, 4.5, 3, 1))
styles <- list(c("black", 1), c("#555555", 2), c("#999999", 3))
plot(years, curves[[1]], type = "n", ylim = c(0, 105), xaxs = "i", yaxs = "i",
     xlab = "Years after suburban deaths rise", ylab = "Pairs left, percent of no change",
     main = "What the chosen sites would show (checked on separate runs)", cex.main = 0.8)
for (i in seq_along(curves)) {
  lines(years, curves[[i]], lwd = 3, col = styles[[i]][1], lty = as.integer(styles[[i]][2]))
}
abline(h = 80, lwd = 0.6)
text(25, 83, "20% down", adj = 1, cex = 0.7)
legend("bottomleft", bty = "n", cex = 0.75, lwd = 3, lty = 1:3, seg.len = 4,
       col = c("black", "#555555", "#999999"), legend = names(curves))
mtext("Where to watch for a decline (made-up rates)", outer = TRUE, line = -1.2, cex = 0.9)
dev.off()
cat("\nSaved results/monitoring_sites.csv and two pictures\n")
