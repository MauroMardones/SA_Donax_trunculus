# 03_figures_mcrs.R: mapas de calor, cajas, probabilidades, balance y Kobe.
# Lee lo que corrieron 01 y 02, no corre SS3.
library(here)
library(ggplot2)

recs <- c("Mean recruitment" = "rec_mean", "Stock-recruitment curve" = "rec_curve")
mcrs <- 22:26
yrs  <- 2024:2033

read_dq <- function(d) {
  x <- readLines(file.path(d, "Report.sso"), warn = FALSE)
  function(lab) {
    tk <- strsplit(grep(paste0("^", lab, " "), x, value = TRUE)[1], " +")[[1]]
    as.numeric(tk[2:3])
  }
}
res <- do.call(rbind, lapply(names(recs), function(r) {
  do.call(rbind, lapply(mcrs, function(m) {
    dq  <- read_dq(here("EM", "proj", recs[[r]], paste0("mcrs_", m)))
    one <- function(lab, var) {
      v <- sapply(paste0(lab, "_", yrs), dq)
      data.frame(Recruitment = r, MCRS = m, Yr = yrs, var = var, est = v[1, ], sd = v[2, ])
    }
    rbind(one("Bratio", "B/B0"), one("ForeCatch", "Catch (t)"), one("F", "F (ages 1-3)"))
  }))
}))
rownames(res) <- NULL
res$Recruitment <- factor(res$Recruitment, levels = names(recs))
res$MCRS_f <- factor(res$MCRS)

# Error estandar asintotico -> lognormal (evita valores negativos): mediana = estimado
res$s <- sqrt(log(1 + (res$sd / res$est)^2))
p_above <- function(ref, est, s) plnorm(ref, log(est), s, lower.tail = FALSE)

th <- theme_bw(base_size = 11) +
  theme(panel.grid = element_blank(), strip.background = element_rect(fill = "grey95"),
        legend.position = "bottom")
sv <- function(p, name, w, h) ggsave(here("Fig", name), p, width = w, height = h, dpi = 300)

# 1. Mapa de calor: probabilidad de superar cada punto de referencia --------
bb <- res[res$var == "B/B0", ]
lim_msy <- read_dq(here("EM", "base"))("B_MSY/SSB_unfished")[1]
pr <- do.call(rbind, lapply(list(c("P(B/B0 > 0.10)", 0.10),
                                 c("P(B > BMSY)", lim_msy),
                                 c("P(B/B0 > 0.20)", 0.20)), function(k) {
  cbind(bb[, c("Recruitment", "MCRS_f", "Yr")], ref = k[1],
        p = p_above(as.numeric(k[2]), bb$est, bb$s))
}))
pr$ref <- factor(pr$ref, levels = unique(pr$ref))
g1 <- ggplot(pr, aes(factor(Yr), MCRS_f, fill = p)) +
  geom_tile(colour = "white", linewidth = 0.6) +
  geom_text(aes(label = round(100 * p), colour = p > 0.45), size = 2.8, show.legend = FALSE) +
  scale_colour_manual(values = c("FALSE" = "grey20", "TRUE" = "white")) +
  scale_fill_gradient(low = "#EEF4FB", high = "#0B4F94", limits = c(0, 1),
                      labels = function(x) paste0(100 * x, "%"), name = "Probability",
                      guide = guide_colourbar(barwidth = 12)) +
  facet_grid(ref ~ Recruitment) +
  labs(x = "Year", y = "MCRS (mm)") + th +
  theme(axis.text.x = element_text(angle = 90, vjust = 0.5))
sv(g1, "mcrs_heatmap_probability.png", 9, 7)

# 2. Mapa de calor: cambio relativo a 25 mm ---------------------------------
rel <- merge(res, setNames(res[res$MCRS == 25, c("Recruitment", "Yr", "var", "est")],
                           c("Recruitment", "Yr", "var", "ref25")))
rel$chg <- 100 * (rel$est / rel$ref25 - 1)
rel <- rel[rel$var != "F (ages 1-3)" & rel$MCRS != 25, ]
rel$var <- factor(ifelse(rel$var == "B/B0", "Spawning biomass", "Catch"),
                  levels = c("Spawning biomass", "Catch"))
g2 <- ggplot(rel, aes(factor(Yr), MCRS_f, fill = pmax(pmin(chg, 80), -80))) +
  geom_tile(colour = "white", linewidth = 0.6) +
  geom_text(aes(label = ifelse(abs(chg) < 0.5, "0", sprintf("%+.0f", chg)), colour = abs(chg) > 50), size = 2.8,
            show.legend = FALSE) +
  scale_colour_manual(values = c("FALSE" = "grey20", "TRUE" = "white")) +
  scale_fill_gradient2(low = "#B5421A", mid = "#F0F0EE", high = "#0B4F94", midpoint = 0,
                       limits = c(-80, 80), name = "Change relative to 25 mm (%)",
                       guide = guide_colourbar(barwidth = 12)) +
  facet_grid(var ~ Recruitment) +
  labs(x = "Year", y = "MCRS (mm)") + th +
  theme(axis.text.x = element_text(angle = 90, vjust = 0.5))
sv(g2, "mcrs_heatmap_change.png", 9, 5.5)

# 3. Cajas en 2033: percentiles 5, 25, 50, 75 y 95 de la distribucion aproximada
bx <- res[res$Yr == 2033, ]
qn <- function(p) qlnorm(p, log(bx$est), bx$s)
bx <- cbind(bx, q05 = qn(.05), q25 = qn(.25), q50 = qn(.5), q75 = qn(.75), q95 = qn(.95))
bx$var <- factor(bx$var, levels = c("B/B0", "Catch (t)", "F (ages 1-3)"))
hl <- data.frame(var = factor("B/B0", levels = levels(bx$var)), y = 0.20)
g3 <- ggplot(bx, aes(MCRS_f)) +
  geom_boxplot(aes(ymin = q05, lower = q25, middle = q50, upper = q75, ymax = q95,
                   fill = MCRS == 25), stat = "identity", width = 0.55, linewidth = 0.4) +
  geom_hline(data = hl, aes(yintercept = y), linetype = 2) +
  scale_fill_manual(values = c("FALSE" = "#A9C8E8", "TRUE" = "#0072B2"),
                    labels = c("FALSE" = "Alternative", "TRUE" = "Current (25 mm)"), name = NULL) +
  facet_grid(var ~ Recruitment, scales = "free_y", switch = "y") +
  expand_limits(y = 0) +
  labs(x = "MCRS (mm)", y = NULL) + th +
  theme(strip.placement = "outside")
sv(g3, "mcrs_boxplot_2033.png", 7.5, 8)

# 4. Balance entre biomasa y captura en 2033, relativo a 25 mm --------------
w <- merge(rel[rel$Yr == 2033 & rel$var == "Spawning biomass", c("Recruitment", "MCRS", "chg")],
           rel[rel$Yr == 2033 & rel$var == "Catch", c("Recruitment", "MCRS", "chg")],
           by = c("Recruitment", "MCRS"), suffixes = c("_b", "_c"))
w <- rbind(w, data.frame(Recruitment = factor(names(recs), levels = names(recs)),
                         MCRS = 25, chg_b = 0, chg_c = 0))
w <- w[order(w$Recruitment, w$MCRS), ]
g4 <- ggplot(w, aes(chg_b, chg_c)) +
  geom_hline(yintercept = 0, colour = "grey75") + geom_vline(xintercept = 0, colour = "grey75") +
  geom_path(colour = "grey55") +
  geom_point(aes(fill = MCRS == 25), shape = 21, size = 3.5, show.legend = FALSE) +
  geom_text(aes(label = MCRS), vjust = -1.1, size = 3.4) +
  scale_fill_manual(values = c("FALSE" = "#A9C8E8", "TRUE" = "#0072B2")) +
  scale_x_continuous(limits = c(-110, 90)) + scale_y_continuous(limits = c(-100, 45)) +
  facet_wrap(~Recruitment) +
  labs(x = "Change in spawning biomass in 2033 relative to 25 mm MCRS (%)",
       y = "Change in catch in 2033 (%)") + th
sv(g4, "mcrs_tradeoff.png", 8, 4.2)

# 5. Kobe del modelo base ---------------------------------------------------
dq   <- read_dq(here("EM", "base"))
yk   <- 2005:2023
kobe <- data.frame(Yr = yk,
                   b = sapply(paste0("SSB_", yk), function(l) dq(l)[1]) / dq("SSB_MSY")[1],
                   f = sapply(paste0("F_", yk), function(l) dq(l)[1]) / dq("annF_MSY")[1])
g5 <- ggplot(kobe, aes(b, f)) +
  annotate("rect", xmin = 0, xmax = 1, ymin = 1, ymax = Inf, fill = "#F6D5CB") +
  annotate("rect", xmin = 1, xmax = Inf, ymin = 0, ymax = 1, fill = "#D5E9D8") +
  annotate("rect", xmin = 0, xmax = 1, ymin = 0, ymax = 1, fill = "#FBF0C9") +
  annotate("rect", xmin = 1, xmax = Inf, ymin = 1, ymax = Inf, fill = "#FBF0C9") +
  geom_hline(yintercept = 1, linetype = 2) + geom_vline(xintercept = 1, linetype = 2) +
  geom_path(colour = "grey40") + geom_point(size = 1.8) +
  geom_point(data = kobe[kobe$Yr == 2023, ], size = 3.5) +
  geom_text(data = kobe[kobe$Yr %in% c(2005, 2010, 2012, 2016, 2019, 2021, 2023), ],
            aes(label = Yr), nudge_x = 0.12, hjust = 0, size = 3.2) +
  scale_x_continuous(limits = c(0, 1.12 * max(kobe$b)), expand = c(0, 0)) +
  scale_y_continuous(limits = c(0, 1.12 * max(1, kobe$f)), expand = c(0, 0)) +
  labs(x = expression(SSB/SSB[MSY]), y = expression(F/F[MSY])) + th
sv(g5, "base_kobe.png", 6, 4.8)

out <- merge(bx[bx$var == "B/B0", c("Recruitment", "MCRS", "est", "q05", "q95")],
             reshape(pr[pr$Yr == 2033, c("Recruitment", "MCRS_f", "ref", "p")],
                     idvar = c("Recruitment", "MCRS_f"), timevar = "ref", direction = "wide"),
             by.x = c("Recruitment", "MCRS"), by.y = c("Recruitment", "MCRS_f"))
write.csv(out, here("EM", "proj", "mcrs_probabilities_2033.csv"), row.names = FALSE)
print(out, digits = 2)
