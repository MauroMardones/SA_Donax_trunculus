# 02_projections.R: proyecciones 2024-2033 por MCRS, todas desde EM/base
library(r4ss)
library(here)
library(dplyr)
library(ggplot2)

mcrs     <- 22:26
F_years  <- 2021:2023    # F futura = media de estos anos, igual para todas las MCRS
dir_base <- here("EM", "base")
exe      <- here("executable", "ss3_opt_osx_arm64")
stopifnot(file.exists(exe), file.exists(file.path(dir_base, "Report.sso")))

base     <- r4ss::SS_output(dir_base, verbose = FALSE, printstats = FALSE)
L50_base <- base$parameters["Size_inflection_COMERCIAL(1)", "Value"]
F_proj   <- mean(base$timeseries[base$timeseries$Yr %in% F_years, "F:_1"])   # apical, la que usa forecast.ss
yrs      <- 2024:2033

# Reclutamiento futuro: 3 = media de 2004-2023 (principal), 0 = curva Beverton-Holt (sensibilidad)
rec_opts <- c("Mean recruitment" = 3, "Stock-recruitment curve" = 0)
rec_dirs <- c("Mean recruitment" = "rec_mean", "Stock-recruitment curve" = "rec_curve")

setup_run <- function(m, rec) {
  d <- here("EM", "proj", rec_dirs[[rec]], paste0("mcrs_", m))
  dir.create(d, recursive = TRUE, showWarnings = FALSE)
  file.copy(file.path(dir_base, c("starter.ss", "data.ss", "control.ss", "forecast.ss")),
            d, overwrite = TRUE)

  # L50 comercial distinta solo desde 2024
  dat <- r4ss::SS_readdat(file.path(d, "data.ss"), verbose = FALSE)
  ctl <- r4ss::SS_readctl(file.path(d, "control.ss"), datlist = dat, verbose = FALSE)
  ctl$N_Block_Designs    <- 1
  ctl$blocks_per_pattern <- 1
  ctl$Block_Design       <- list(range(yrs))
  ctl$time_vary_auto_generation[5] <- 1
  ctl$size_selex_parms[1, c("Block", "Block_Fxn")] <- c(1, 2)
  L50 <- L50_base + (m - 25) / 10
  ctl$size_selex_parms_tv <- data.frame(LO = 0.02, HI = 6, INIT = L50, PRIOR = L50,
                                        PR_SD = 0.5, PR_type = 0, PHASE = -4)
  r4ss::SS_writectl(ctl, file.path(d, "control.ss"), overwrite = TRUE, verbose = FALSE)

  # F constante, selectividad anual, sin regla de control
  fc <- r4ss::SS_readforecast(file.path(d, "forecast.ss"), verbose = FALSE)
  fc$Forecast            <- 5
  fc$F_scalar            <- F_proj
  fc$Fcast_selex         <- 1
  fc$ControlRuleMethod   <- 0
  fc$fcast_rec_option    <- rec_opts[[rec]]
  fc$fcast_rec_val       <- 1
  fc$Fcast_years[5:6]    <- c(2004, 2023)    # anos de la media de reclutamiento
  r4ss::SS_writeforecast(fc, dir = d, overwrite = TRUE, verbose = FALSE)

  r4ss::run(dir = d, exe = exe, skipfinished = FALSE)
  r4ss::SS_output(d, verbose = FALSE, printstats = FALSE)
}

grid <- expand.grid(MCRS = mcrs, rec = names(rec_opts), stringsAsFactors = FALSE)
mods <- Map(setup_run, grid$MCRS, grid$rec)
names(mods) <- paste(grid$MCRS, grid$rec, sep = "|")
split_id <- function(x) tidyr::separate(x, id, c("MCRS", "Recruitment"), sep = "\\|")

# Control: el ajuste historico debe ser identico en todas
chk <- bind_rows(lapply(mods, function(x) data.frame(
  LogL     = x$likelihoods_used["TOTAL", "values"],
  BB0_2023 = x$derived_quants["Bratio_2023", "Value"])), .id = "id") |> split_id()
print(chk)
stopifnot(diff(range(chk$LogL)) < 0.01, diff(range(chk$BB0_2023)) < 0.001)

proj <- bind_rows(lapply(mods, function(x) {
  q <- x$derived_quants
  data.frame(Yr      = c(2023, yrs),
             BB0     = q[paste0("Bratio_", c(2023, yrs)), "Value"],
             BB0_sd  = q[paste0("Bratio_", c(2023, yrs)), "StdDev"],
             Recr    = q[paste0("Recr_", c(2023, yrs)), "Value"],
             Fmean   = q[paste0("F_", c(2023, yrs)), "Value"],
             Catch   = c(NA, q[paste0("ForeCatch_", yrs), "Value"]))
}), .id = "id") |>
  split_id() |>
  mutate(Recruitment = factor(Recruitment, levels = names(rec_opts)),
         s_log = sqrt(log(1 + (BB0_sd / BB0)^2)),                # aprox. lognormal
         p_lim = plnorm(0.20, log(BB0), s_log, lower.tail = FALSE),
         p_tar = plnorm(0.40, log(BB0), s_log, lower.tail = FALSE))

tab <- proj |>
  dplyr::filter(Yr > 2023) |>
  group_by(Recruitment, MCRS) |>
  summarise(BB0_2033 = dplyr::last(BB0), p_lim_2033 = dplyr::last(p_lim), p_tar_2033 = dplyr::last(p_tar),
            catch_mean = mean(Catch), catch_2033 = dplyr::last(Catch), recr_2033 = dplyr::last(Recr), .groups = "drop")
print(tab)

write.csv(proj, here("EM", "proj", "projections.csv"), row.names = FALSE)
write.csv(tab,  here("EM", "proj", "projections_summary.csv"), row.names = FALSE)

p <- ggplot(proj, aes(Yr, BB0, colour = MCRS, fill = MCRS)) +
  geom_ribbon(aes(ymin = pmax(BB0 - 1.96 * BB0_sd, 0), ymax = BB0 + 1.96 * BB0_sd),
              alpha = 0.10, colour = NA) +
  geom_line(linewidth = 0.8) +
  geom_hline(yintercept = c(0.2, 0.4), linetype = 2) +
  facet_wrap(~Recruitment) +
  scale_x_continuous(breaks = seq(2023, 2033, 2)) +
  labs(x = NULL, y = expression(B/B[0]), colour = "MCRS (mm)", fill = "MCRS (mm)") +
  theme_bw()
ggsave(here("Fig", "projections_BB0.png"), p, width = 9, height = 4, dpi = 300)
