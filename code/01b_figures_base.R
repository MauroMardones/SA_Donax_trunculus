# 01b_figures_base.R: figuras de diagnostico, lee lo que ya corrio 01_run_base.R
library(r4ss)
library(here)
library(ggplot2)

fig_dir <- here("Fig")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)
save_fig <- function(p, name, w = 7, h = 4) {
  ggsave(file.path(fig_dir, name), p, width = w, height = h, dpi = 300)
}
base <- r4ss::SS_output(here("EM", "base"), verbose = FALSE, printstats = FALSE)

# Retrospectivo
retro_dirs <- here("EM", "base_retro", "retrospectives", paste0("retro", 0:-5))
if (all(file.exists(file.path(retro_dirs, "Report.sso")))) {
  rs  <- r4ss::SSsummarize(r4ss::SSgetoutput(dirvec = retro_dirs, verbose = FALSE), verbose = FALSE)
  rho <- unlist(r4ss::SSmohnsrho(rs, endyrvec = 2023:2018, startyr = 2004, verbose = FALSE)[
    c("AFSC_Hurtado_SSB", "AFSC_Hurtado_F", "AFSC_Hurtado_Bratio")])
  print(rho)
  write.csv(data.frame(metric = names(rho), rho = rho),
            here("EM", "base_retro", "mohns_rho.csv"), row.names = FALSE)

  peel <- function(x, prefix, label) {
    x <- x[grepl(paste0("^", prefix, "_[0-9]{4}$"), x$Label), ]
    do.call(rbind, lapply(1:6, function(i) {
      z <- data.frame(Yr = as.numeric(x$Yr), value = x[[i]], endyr = 2024 - i, var = label)
      z[z$Yr >= 2004 & z$Yr <= 2024 - i, ]
    }))
  }
  rt <- rbind(peel(rs$SpawnBio, "SSB", "SSB (t)"),
              peel(rs$Bratio, "Bratio", "B/B0"),
              peel(rs$Fvalue, "F", "F (ages 1-3)"))
  rt$var <- factor(rt$var, levels = c("SSB (t)", "B/B0", "F (ages 1-3)"))
  lab <- data.frame(
    var   = factor(levels(rt$var), levels = levels(rt$var)),
    x     = c(Inf, Inf, -Inf), hj = c(1.1, 1.1, -0.1),
    label = sprintf("Mohn's rho = %.2f", rho[c("AFSC_Hurtado_SSB", "AFSC_Hurtado_Bratio", "AFSC_Hurtado_F")]))
  save_fig(ggplot(rt, aes(Yr, value, colour = factor(endyr))) +
             geom_line(linewidth = 0.7) +
             geom_text(data = lab, aes(x = x, y = Inf, label = label, hjust = hj),
                       vjust = 1.8, size = 3.8, colour = "black", inherit.aes = FALSE) +
             facet_wrap(~var, scales = "free_y", ncol = 1) +
             scale_colour_viridis_d(end = 0.9) +
             labs(x = "Year", y = NULL, colour = "Last year") + theme_bw(),
           "base_retrospective.png", 7, 8)
} else message("Falta el retrospectivo")

# Perfil de R0
f <- here("EM", "base_profile_R0", "profile_R0.csv")
if (file.exists(f)) {
  prof  <- read.csv(f)
  comps <- c(TOTAL = "Total", Survey = "Indices", Length_comp = "Length comps",
             Catch = "Catch", Recruitment = "Recruitment")
  pl <- do.call(rbind, lapply(names(comps), function(k) {
    data.frame(R0 = prof$Value, dLL = prof[[k]] - min(prof[[k]]), comp = comps[[k]])
  }))
  save_fig(ggplot(pl, aes(R0, dLL, colour = comp)) +
             geom_line(linewidth = 0.8) + geom_point(size = 1.3) +
             geom_hline(yintercept = 1.92, linetype = 2) +
             labs(x = expression(ln(R[0])), y = "Change in negative log-likelihood",
                  colour = NULL) + theme_bw(),
           "base_profile_R0.png")
} else message("Falta el perfil de R0")

# Jitter
f <- here("EM", "base_jitter", "jitter_LogL.csv")
if (file.exists(f)) {
  jd <- read.csv(f)
  save_fig(ggplot(jd[!is.na(jd$LogL), ], aes(run, LogL)) +
             geom_point() +
             geom_hline(yintercept = base$likelihoods_used["TOTAL", "values"], colour = "red") +
             labs(x = "Jitter run", y = "Negative log-likelihood") + theme_bw(),
           "base_jitter.png")
} else message("Falta el jitter")
