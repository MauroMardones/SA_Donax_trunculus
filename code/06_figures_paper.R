# 06_figures_paper.R: figuras del manuscrito (1 a 7) en Fig/paper y selectividad del suplementario 1.
# Lee lo que corrieron 01, 02 y 04, no corre SS3.
library(here)
library(ggplot2)
library(patchwork)

out <- here("Fig", "paper")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
save_fig <- function(p, n, w, h) {
  f <- file.path(out, paste0("Figure_", n))
  ggsave(paste0(f, ".png"),  p, width = w, height = h, dpi = 300, bg = "white")
  ggsave(paste0(f, ".tiff"), p, width = w, height = h, dpi = 300, bg = "white", compression = "lzw")
}

base <- r4ss::SS_output(here("EM", "base"), verbose = FALSE, printstats = FALSE)
par  <- function(x) base$parameters[x, "Value"]
mcrs <- 22:26
recs <- c("Mean recruitment" = "rec_mean", "Stock-recruitment curve" = "rec_curve")
cols <- c("22" = "#000000", "23" = "#cccccc", "24" = "#999999", "25" = "#ca0020", "26" = "#666666")
ltys <- c("22" = "solid", "23" = "dashed", "24" = "dotted", "25" = "solid", "26" = "dotdash")
sc   <- scale_colour_manual(values = cols, name = "MCRS (mm)")
sl   <- scale_linetype_manual(values = ltys, name = "MCRS (mm)")
fill <- scale_fill_manual(values = c("FALSE" = "#cccccc", "TRUE" = "#ca0020"),
                          labels = c("FALSE" = "Alternative", "TRUE" = "Current (25 mm)"), name = NULL)
th   <- theme_bw(base_size = 10) +
  theme(panel.grid = element_blank(), strip.background = element_rect(fill = "grey95"),
        legend.position = "bottom", plot.tag = element_text(face = "bold"))

# Series con error estandar desde Report.sso
read_ts <- function(d, lab, var) {
  x  <- readLines(file.path(d, "Report.sso"), warn = FALSE)
  tk <- strsplit(grep(paste0("^", lab, "_[0-9]{4} "), x, value = TRUE), " +")
  data.frame(Yr = as.numeric(sub(".*_", "", sapply(tk, `[`, 1))), var = var,
             est = as.numeric(sapply(tk, `[`, 2)), sd = as.numeric(sapply(tk, `[`, 3)))
}
quant <- c(SSB = "SSB (t)", Bratio = "B/B0", F = "F (ages 1-3)", ForeCatch = "Catch (t)")
pj <- do.call(rbind, lapply(names(recs), function(r) do.call(rbind, lapply(mcrs, function(m) {
  d <- here("EM", "proj", recs[[r]], paste0("mcrs_", m))
  cbind(Recruitment = r, MCRS = m, do.call(rbind, lapply(names(quant), function(q) read_ts(d, q, quant[[q]]))))
}))))
pj <- pj[pj$Yr <= 2033, ]
pj$Recruitment <- factor(pj$Recruitment, levels = names(recs))
pj$MCRS_f      <- factor(pj$MCRS)

# Suplementario 1: selectividad estimada y proyectada ------------------------------
len  <- seq(5, 45, 0.1)
L50  <- 10 * par("Size_inflection_COMERCIAL(1)")
wid  <- 10 * par("Size_95%width_COMERCIAL(1)")
sel  <- do.call(rbind, lapply(mcrs, function(m) {
  data.frame(len, MCRS = factor(m), s = 1 / (1 + exp(-log(19) * (len - (L50 + m - 25)) / wid)))
}))
mat  <- data.frame(len, s = 1 / (1 + exp(par("Mat_slope_Fem_GP_1") * (len / 10 - par("Mat50%_Fem_GP_1")))))
lf   <- base$lendbase[base$lendbase$Fleet == 1 & base$lendbase$Yr >= 2018, ]
lf   <- aggregate(Obs ~ Bin, lf, mean)
f2 <- ggplot() +
  geom_col(data = lf, aes(10 * Bin + 0.5, Obs / max(Obs)), fill = "grey88", width = 1) +
  geom_line(data = mat, aes(len, s), linetype = 2, colour = "grey45", linewidth = 0.7) +
  geom_line(data = sel, aes(len, s, colour = MCRS, linetype = MCRS), linewidth = 0.8) +
  geom_line(data = sel[sel$MCRS == 25, ], aes(len, s, colour = MCRS, linetype = MCRS), linewidth = 0.8) +
  annotate("text", x = 9, y = 0.62, label = "Maturity", hjust = 1, size = 3.2, colour = "grey35") +
  sc + sl + coord_cartesian(xlim = c(5, 45)) + scale_x_continuous(breaks = seq(5, 45, 5)) +
  labs(x = "Shell length (mm)", y = "Proportion") + th
ggsave(here("Fig", "selectivity_mcrs.png"), f2, width = 6.5, height = 4, dpi = 300, bg = "white")

# Figura 4: serie historica y proyeccion, reclutamiento medio ----------------
hs <- do.call(rbind, lapply(names(quant)[1:3], function(q) read_ts(here("EM", "base"), q, quant[[q]])))
hs <- hs[hs$Yr %in% 2004:2023, ]
m1 <- pj[pj$Recruitment == "Mean recruitment" & pj$Yr >= 2023, ]
panel <- function(v, ylab) {
  h  <- hs[hs$var == v, ]
  p  <- m1[m1$var == v, ]
  p5 <- p[p$MCRS == 25, ]
  band <- function(d, col) geom_ribbon(data = d, aes(Yr, ymin = pmax(est - 1.96 * sd, 0), ymax = est + 1.96 * sd),
                                       fill = col, alpha = 0.2)
  g <- ggplot() + geom_vline(xintercept = 2023, colour = "grey70") +
    band(h, "grey30") + band(p5, cols[["25"]]) +
    geom_line(data = h, aes(Yr, est), colour = "grey30", linewidth = 0.8)
  if (v == "B/B0") g <- g +
      geom_hline(yintercept = c(0.20, 0.40), linetype = 2, linewidth = 0.4) +
      annotate("text", x = c(2004, 2033), y = c(0.20, 0.40), label = c("Limit (0.20)", "Target (0.40)"),
               hjust = c(0, 1), vjust = c(1.6, -0.5), size = 2.8)
  g + geom_line(data = p, aes(Yr, est, colour = MCRS_f, linetype = MCRS_f), linewidth = 0.8) +
    geom_line(data = p5, aes(Yr, est, colour = MCRS_f, linetype = MCRS_f), linewidth = 0.8) + sc + sl +
    expand_limits(y = 0) + scale_x_continuous(breaks = seq(2005, 2033, 7)) +
    labs(x = "Year", y = ylab) + th + theme(legend.key.width = unit(1.1, "cm"))
}
f5 <- panel("SSB (t)", "SSB (t)") + panel("B/B0", expression(B/B[0])) + panel("F (ages 1-3)", "F (ages 1-3)") +
  plot_layout(guides = "collect", nrow = 1) + plot_annotation(tag_levels = "A") & theme(legend.position = "bottom")
save_fig(f5, 4, 10, 3.9)

# Figura 5: cajas en 2033 y balance entre biomasa y captura -----------------
bx <- pj[pj$Yr == 2033 & pj$var != "SSB (t)", ]
s  <- sqrt(log(1 + (bx$sd / bx$est)^2))
for (k in c(5, 25, 50, 75, 95)) bx[[paste0("q", k)]] <- qlnorm(k / 100, log(bx$est), s)
box <- function(v, ylab, strip = FALSE) {
  g <- ggplot(bx[bx$var == v, ], aes(MCRS_f)) +
    geom_boxplot(aes(ymin = q5, lower = q25, middle = q50, upper = q75, ymax = q95, fill = MCRS == 25),
                 stat = "identity", width = 0.55, linewidth = 0.35) +
    fill + facet_wrap(~Recruitment) + expand_limits(y = 0) + labs(x = "MCRS (mm)", y = ylab) + th
  if (v == "B/B0") g <- g + geom_hline(yintercept = 0.20, linetype = 2, linewidth = 0.4)
  if (!strip) g <- g + theme(strip.text = element_blank(), strip.background = element_blank())
  g
}
rel <- function(v) {
  z <- pj[pj$Yr == 2033 & pj$var == v, ]
  r <- z[z$MCRS == 25, ]
  data.frame(Recruitment = z$Recruitment, MCRS = z$MCRS, chg = 100 * (z$est / r$est[match(z$Recruitment, r$Recruitment)] - 1))
}
tr <- merge(rel("SSB (t)"), rel("Catch (t)"), by = c("Recruitment", "MCRS"), suffixes = c("_b", "_c"))
tr <- tr[order(tr$Recruitment, tr$MCRS), ]
p4 <- ggplot(tr, aes(chg_b, chg_c)) +
  geom_hline(yintercept = 0, colour = "grey75") + geom_vline(xintercept = 0, colour = "grey75") +
  geom_path(colour = "grey55") +
  geom_point(aes(fill = MCRS == 25), shape = 21, size = 3, show.legend = FALSE) +
  geom_text(aes(label = MCRS), vjust = -1, size = 3) + fill +
  scale_x_continuous(expand = expansion(mult = 0.1)) + scale_y_continuous(expand = expansion(mult = c(0.1, 0.3))) +
  facet_wrap(~Recruitment) +
  labs(x = "Change in SSB (%)", y = "Change in catch (%)") + th +
  theme(strip.text = element_blank(), strip.background = element_blank())
f6 <- box("B/B0", expression(B/B[0]), TRUE) / box("Catch (t)", "Catch (t)") / box("F (ages 1-3)", "F (ages 1-3)") / p4 +
  plot_layout(guides = "collect", heights = c(1, 1, 1, 1.15)) + plot_annotation(tag_levels = "A") &
  theme(legend.position = "bottom")
save_fig(f6, 5, 7, 9.5)

# Figura 6: probabilidad de superar los puntos de referencia ----------------
bb   <- pj[pj$var == "B/B0" & pj$Recruitment == "Mean recruitment" & pj$Yr >= 2024, ]
sb   <- sqrt(log(1 + (bb$sd / bb$est)^2))
bmsy <- base$derived_quants["B_MSY/SSB_unfished", "Value"]
pr <- do.call(rbind, lapply(list(c("P(B/B0 > 0.20)", 0.20), c("P(B > BMSY)", bmsy)), function(k) {
  data.frame(MCRS_f = bb$MCRS_f, Yr = bb$Yr, ref = k[1],
             p = 100 * plnorm(as.numeric(k[2]), log(bb$est), sb, lower.tail = FALSE))
}))
pr$ref <- factor(pr$ref, levels = unique(pr$ref), labels = c("P(B/B[0] > '0.20')", "P(B > B[MSY])"))
f7 <- ggplot(pr, aes(factor(Yr), MCRS_f, fill = p)) +
  geom_tile(colour = "white", linewidth = 0.6) +
  geom_text(aes(label = sprintf("%.0f", p), colour = p > 50), size = 3, show.legend = FALSE) +
  scale_colour_manual(values = c("FALSE" = "grey20", "TRUE" = "white")) +
  scale_fill_gradient(low = "#F2F6FB", high = "#0B4F94", limits = c(0, 100), name = "Probability (%)",
                      guide = guide_colourbar(barwidth = 10, barheight = 0.6)) +
  facet_wrap(~ref, ncol = 1, labeller = label_parsed) +
  scale_x_discrete(expand = c(0, 0)) + scale_y_discrete(expand = c(0, 0)) +
  labs(x = "Year", y = "MCRS (mm)") + th
save_fig(f7, 6, 6.5, 5.2)

# Figura 7: sensibilidades --------------------------------------------------
se <- read.csv(here("EM", "sens", "sensitivities.csv"))
se$case <- factor(se$case, levels = rev(unique(se$case)))
rf <- se[se$MCRS == 25, ]
lolli <- function(v, xlab) {
  ggplot(rf, aes(.data[[v]], case)) +
    geom_segment(aes(x = 0, xend = .data[[v]], yend = case), colour = "grey75") +
    geom_point(aes(fill = case == "Base model"), shape = 21, size = 2.8, show.legend = FALSE) +
    fill + expand_limits(x = 0) + labs(x = xlab, y = NULL) + th
}
no_y <- theme(axis.text.y = element_blank(), axis.ticks.y = element_blank())
ch <- se[se$MCRS %in% c(22, 26), ]
p3 <- ggplot(ch, aes(SSB_change, case, colour = factor(MCRS))) +
  geom_vline(xintercept = 0, colour = "grey50") +
  geom_segment(aes(x = 0, xend = SSB_change, yend = case), colour = "grey75") +
  geom_point(size = 2.8) + sc + labs(x = "Change in SSB in 2033 (%)", y = NULL) + th
f8 <- lolli("BB0_2023", expression(B/B[0]~"in 2023")) + (lolli("F_2023", "F in 2023 (ages 1-3)") + no_y) + (p3 + no_y) +
  plot_annotation(tag_levels = "A")
save_fig(f8, 7, 9, 4.8)

# Figuras 1 a 3: copias con el numero final
src <- c("1" = here("docs", "review_1", "Figure_1"), "2" = here("docs", "review_1", "Figure_3"),
         "3" = here("Fig", "Figure_4"))
for (n in names(src)) for (ext in c("jpeg", "tiff")) {
  file.copy(paste0(src[[n]], ".", ext), file.path(out, paste0("Figure_", n, ".", ext)), overwrite = TRUE)
}

message("Figuras listas en ", out)
