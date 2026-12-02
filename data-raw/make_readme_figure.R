# Builds man/figures/heri_firenze.png used in README.md / README.it.md.
# Run from the package root with the study data available.
library(mapheatrisk)
b <- mhr_boundaries("firenze", "comuni")
d <- heri_city("firenze", "day")
n <- heri_city("firenze", "night")
png("man/figures/heri_firenze.png", width = 1600, height = 860, res = 150)
par(mfrow = c(1, 2), oma = c(3, 0, 0, 0))
plot_heri(d$heri_class, b, main = "Day / Giorno", axes = FALSE, legend = FALSE,
          mar = c(0.5, 0.5, 2, 0.5))
plot_heri(n$heri_class, b, main = "Night / Notte", axes = FALSE, legend = FALSE,
          mar = c(0.5, 0.5, 2, 0.5))
par(fig = c(0, 1, 0, 1), oma = c(0, 0, 0, 0), mar = c(0, 0, 0, 0), new = TRUE)
plot(0, 0, type = "n", axes = FALSE, xlab = "", ylab = "")
legend("bottom", legend = c("very low", "low", "moderate", "high", "very high"),
       fill = heri_palette(), horiz = TRUE, bty = "n", cex = 1.1, inset = 0.01)
dev.off()
