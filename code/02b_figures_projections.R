# 02b_figures_projections.R: historico + proyeccion. Lee lo que corrieron 01 y 02, no corre SS3
library(here)
library(ggplot2)
library(patchwork)

base <- r4ss::SS_output(here("EM", "base"), verbose = FALSE, printstats = FALSE)
proj <- read.csv(here("EM", "proj", "projections.csv"))
recs <- c("Mean recruitment" = "rec_mean", "Stock-recruitment curve" = "rec_curve")

# SSB y F con su error estandar, desde las cantidades derivadas de cada Report
get_dq <- function(d) {
  x  <- readLines(file.path(d, "Report.sso"), warn = FALSE)
  dq <- function(lab) {
    tk <- strsplit(grep(paste0("^", lab, "_[0-9]{4} "), x, value = TRUE), " +")
    out <- data.frame(Yr  = as.numeric(sub(".*_", "", sapply(tk, `[`, 1))),
                      val = as.numeric(sapply(tk, `[`, 2)),
                      sd  = as.numeric(sapply(tk, `[`, 3)))
    setNames(out, c("Yr", lab, paste0(lab, "_sd")))
  }
  merge(dq("SSB"), dq("F"), by = "Yr", all.x = TRUE)
}
extra <- do.call(rbind, lapply(names(recs), function(r) {
  do.call(rbind, lapply(sort(unique(proj$MCRS)), function(m) {
    cbind(MCRS = m, Recruitment = r, get_dq(here("EM", "proj", recs[[r]], paste0("mcrs_", m))))
  }))
}))
proj <- merge(proj, extra, by = c("MCRS", "Recruitment", "Yr"))
proj$MCRS        <- factor(proj$MCRS)
proj$Recruitment <- factor(proj$Recruitment, levels = names(recs))
p25 <- proj[proj$MCRS == "25", ]

q    <- base$derived_quants
yrs  <- 2004:2023
hist <- merge(data.frame(Yr   = yrs,
                         BB0  = q[paste0("Bratio_", yrs), "Value"],
                         BBsd = q[paste0("Bratio_", yrs), "StdDev"]),
              get_dq(here("EM", "base")), by = "Yr")
land <- base$catch[base$catch$Yr %in% yrs & base$catch$Fleet == 1, c("Yr", "Obs")]

cols <- c("22" = "#000000", "23" = "#cccccc", "24" = "#999999", "25" = "#ca0020", "26" = "#666666")
ltys <- c("22" = "solid", "23" = "dashed", "24" = "dotted", "25" = "solid", "26" = "dotdash")
sc   <- list(scale_colour_manual(values = cols, name = "MCRS (mm)"),
             scale_linetype_manual(values = ltys, name = "MCRS (mm)"))
sx   <- scale_x_continuous(breaks = seq(2005, 2033, 7), limits = c(2003.5, 2033.5))
vl   <- geom_vline(xintercept = 2023.5, colour = "grey60")
fw   <- facet_wrap(~Recruitment)
ref  <- data.frame(Yr = c(2004, 2033.5), y = c(0.20, 0.40), lab = c("Limit (0.20)", "Target (0.40)"),
                   hj = c(0, 1), vj = c(1.6, -0.5))

band <- function(data, v, sdv, col = "grey30") {
  data <- data[!is.na(data[[v]]), ]
  data$lo <- pmax(data[[v]] - 1.96 * data[[sdv]], 0)
  data$hi <- data[[v]] + 1.96 * data[[sdv]]
  geom_ribbon(data = data, aes(Yr, ymin = lo, ymax = hi), fill = col, alpha = 0.2)
}

p_ssb <- ggplot() +
  band(hist, "SSB", "SSB_sd") + band(p25, "SSB", "SSB_sd", "#ca0020") +
  geom_line(data = hist, aes(Yr, SSB), colour = "grey35", linewidth = 0.8) +
  geom_line(data = proj, aes(Yr, SSB, colour = MCRS, linetype = MCRS), linewidth = 0.8) +
  vl + fw + sx + sc +
  labs(x = NULL, y = "SSB (t)") + theme_bw()

p_bb0 <- ggplot() +
  band(hist, "BB0", "BBsd") + band(p25, "BB0", "BB0_sd", "#ca0020") +
  geom_line(data = hist, aes(Yr, BB0), colour = "grey35", linewidth = 0.8) +
  geom_line(data = proj, aes(Yr, BB0, colour = MCRS, linetype = MCRS), linewidth = 0.8) +
  geom_hline(yintercept = 0.20, linetype = 2) +
  geom_hline(yintercept = 0.40, linetype = 2) +
  geom_text(data = ref, aes(Yr, y, label = lab, hjust = hj, vjust = vj), size = 3) +
  vl + fw + sx + sc +
  labs(x = NULL, y = expression(B/B[0])) + theme_bw()

p_f <- ggplot() +
  band(hist, "F", "F_sd") + band(p25, "F", "F_sd", "#ca0020") +
  geom_line(data = hist[!is.na(hist$F), ], aes(Yr, .data$F), colour = "grey35", linewidth = 0.8) +
  geom_line(data = proj, aes(Yr, .data$F, colour = MCRS, linetype = MCRS), linewidth = 0.8) +
  vl + fw + sx + sc +
  labs(x = NULL, y = "F (ages 1-3)") + theme_bw()

p_catch <- ggplot() +
  geom_col(data = land, aes(Yr, Obs), fill = "grey75", width = 0.7) +
  geom_line(data = proj[proj$Yr > 2023, ], aes(Yr, Catch, colour = MCRS, linetype = MCRS), linewidth = 0.8) +
  vl + fw + sx + sc +
  labs(x = "Year", y = "Catch (t)") + theme_bw()

no_strip <- theme(strip.text = element_blank(), strip.background = element_blank())
p <- p_ssb / (p_bb0 + no_strip) / (p_f + no_strip) / (p_catch + no_strip) +
  plot_layout(guides = "collect") & theme(legend.position = "bottom", legend.key.width = unit(1.1, "cm"))
ggsave(here("Fig", "projections_all_series.png"), p, width = 9, height = 11, dpi = 300)

p2 <- p_bb0 / p_catch + plot_layout(guides = "collect") & theme(legend.position = "bottom", legend.key.width = unit(1.1, "cm"))
ggsave(here("Fig", "projections_BB0_catch.png"), p2, width = 9, height = 7, dpi = 300)
