# 05_bootstrap.R: bootstrap parametrico del modelo base (autoconsistencia, no valida supuestos)
library(here)
library(ggplot2)

exe      <- here("executable", "ss3_opt_osx_arm64")
dir_base <- here("EM", "base")
dir_boot <- here("EM", "base_boot")
n_boot   <- 100
yrs      <- 2005:2023
stopifnot(file.exists(exe), file.exists(file.path(dir_base, "Report.sso")))

inputs <- c("starter.ss", "data.ss", "control.ss", "forecast.ss")
fit <- function(d, extras = "-nohess") {
  r4ss::run(dir = d, exe = exe, extras = extras, skipfinished = FALSE, verbose = FALSE)
}

# 1. Generar los conjuntos de datos simulados -------------------------------
d_gen <- file.path(dir_boot, "generate")
dir.create(d_gen, recursive = TRUE, showWarnings = FALSE)
file.copy(file.path(dir_base, inputs), d_gen, overwrite = TRUE)
st <- r4ss::SS_readstarter(file.path(d_gen, "starter.ss"), verbose = FALSE)
st$N_bootstraps <- n_boot + 2                 # 1 = datos, 2 = valores esperados, 3+ = bootstrap
st$seed         <- 1234
r4ss::SS_writestarter(st, dir = d_gen, overwrite = TRUE, verbose = FALSE)
fit(d_gen)
boot_files <- file.path(d_gen, sprintf("data_boot_%03d.ss", seq_len(n_boot)))
stopifnot(all(file.exists(boot_files)))

# 2. Ajustar cada replica ---------------------------------------------------
read_run <- function(d, run) {
  f <- file.path(d, "Report.sso")
  if (!file.exists(f)) return(NULL)
  x  <- readLines(f, warn = FALSE)
  dq <- function(lab) sapply(paste0(lab, "_", yrs, " "), function(l)
    as.numeric(strsplit(x[startsWith(x, l)][1], " +")[[1]][2]))
  ts  <- x[seq(grep("^TIME_SERIES report", x)[1], length(x))]
  col <- match("F:_1", strsplit(trimws(grep("^Area Yr", ts, value = TRUE)[1]), " +")[[1]])
  tk  <- strsplit(trimws(ts[grepl("^1 [0-9]{4} TIME ", ts)]), " +")
  ap  <- as.numeric(sapply(tk, `[`, col))[match(yrs, as.numeric(sapply(tk, `[`, 2)))]
  gr  <- as.numeric(strsplit(grep("^Convergence_Level", x, value = TRUE)[1], " +")[[1]][2])
  data.frame(run = run, Yr = yrs, grad = gr, SSB = dq("SSB"), Recruitment = dq("Recr"),
             BB0 = dq("Bratio"), F = dq("F"), Fapical = ap, row.names = NULL)
}
boot <- do.call(rbind, lapply(seq_len(n_boot), function(i) {
  if (i %% 10 == 0) message("Replica ", i, " de ", n_boot)
  d <- file.path(dir_boot, sprintf("boot_%03d", i))
  dir.create(d, showWarnings = FALSE)
  unlink(file.path(d, "Report.sso"))
  file.copy(file.path(dir_base, inputs), d, overwrite = TRUE)
  file.copy(boot_files[i], file.path(d, "data.ss"), overwrite = TRUE)
  fit(d)
  read_run(d, i)
}))
base <- read_run(dir_base, 0)

# 3. Convergencia, limite de F y sesgo --------------------------------------
Fmax <- as.numeric(sub(" .*", "", trimws(grep("# max F or harvest rate",
               readLines(file.path(dir_base, "control.ss"), warn = FALSE), value = TRUE))))
runs <- aggregate(cbind(grad, Fapical) ~ run, boot, max)
cat("\nReplicas terminadas:         ", nrow(runs), "de", n_boot,
    "\nGradiente > 0.01:            ", sum(runs$grad > 0.01),
    "\nF apical en el limite (", Fmax, "):", sum(runs$Fapical > 0.99 * Fmax),
    "\nF apical maxima, modelo base:", round(max(base$Fapical), 1), "\n\n")

vars <- c(SSB = "SSB", BB0 = "B/B0", F = "F (ages 1-3)", Recruitment = "Recruitment")
re <- do.call(rbind, lapply(names(vars), function(v) {
  data.frame(run = boot$run, Yr = boot$Yr, var = vars[[v]],
             re = 100 * (boot[[v]] / base[[v]][match(boot$Yr, base$Yr)] - 1))
}))
re$var <- factor(re$var, levels = vars)
bias <- do.call(rbind, lapply(split(re, re$var), function(z) {
  data.frame(var = z$var[1], median_bias = median(z$re), q05 = quantile(z$re, .05),
             q95 = quantile(z$re, .95), median_bias_2023 = median(z$re[z$Yr == 2023]))
}))
print(bias, digits = 2, row.names = FALSE)
write.csv(boot, file.path(dir_boot, "bootstrap_runs.csv"), row.names = FALSE)
write.csv(bias, file.path(dir_boot, "bootstrap_bias.csv"), row.names = FALSE)

# 4. Figura: error relativo por ano -----------------------------------------
g <- ggplot(re, aes(factor(Yr), re)) +
  geom_boxplot(fill = "#A9C8E8", outlier.size = 0.6, outlier.alpha = 0.4, linewidth = 0.35) +
  geom_hline(yintercept = 0, colour = "#B5421A") +
  facet_wrap(~var, scales = "free_y") +
  scale_x_discrete(breaks = seq(2005, 2023, 3)) +
  labs(x = "Year", y = "Relative error (%)") +
  theme_bw(base_size = 11) + theme(strip.background = element_rect(fill = "grey95"))
ggsave(here("Fig", "base_bootstrap.png"), g, width = 8, height = 5.5, dpi = 300)
