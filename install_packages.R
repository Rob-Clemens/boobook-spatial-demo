#!/usr/bin/env Rscript
# Installs every R package used in this repository, if you do not have it yet.
#
# Run it once with:   Rscript install_packages.R
# or, in RStudio, open this file and click "Source".
#
# What each package is for, and which steps use it:
#   httr         sends requests to web services            steps 1, 3, 4, 7
#   jsonlite     reads and writes JSON text files          steps 1, 3, 4, 7
#   terra        reads, writes and draws maps              steps 3, 4, 5, 6, 7
#   glmnet       penalised regression (linear classifier)  steps 3, 7
#   maxnet       MaxEnt                                    step 3
#   spOccupancy  occupancy models                          step 4

packages <- c("httr", "jsonlite", "terra", "glmnet", "maxnet", "spOccupancy")
missing <- setdiff(packages, rownames(installed.packages()))
if (length(missing)) {
  cat("Installing:", paste(missing, collapse = ", "), "\n")
  install.packages(missing, repos = "https://cloud.r-project.org")
} else {
  cat("All packages are already installed.\n")
}
# Show the versions you have, which is useful if you need to ask for help.
for (package in packages) {
  cat(sprintf("  %-12s %s\n", package, as.character(packageVersion(package))))
}
