# 01_run_base.R: ajuste y diagnosticos del modelo base (Donax trunculus, GoC)
library(r4ss)
library(here)
library(ggplot2)

run_retro   <- TRUE
run_profile <- TRUE
run_jitter  <- TRUE     # el mas lento
n_jitter    <- 50

dir_base <- here("EM", "base")
exe      <- here("executable", "ss3_opt_osx_arm64")
stopifnot(file.exists(exe), file.exists(file.path(dir_base, "control.ss")))

fig_dir <- here("Fig")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)
save_fig <- function(p, name, w = 7, h = 4) {
  ggsave(file.path(fig_dir, name), p, width = w, height = h, dpi = 300)
}

inputs <- c("starter.ss", "data.ss", "control.ss", "forecast.ss")
new_dir <- function(name) {
  d <- here("EM", name)
  dir.create(d, showWarnings = FALSE)
  file.copy(file.path(dir_base, inputs), d, overwrite = TRUE)
  d
}

# 1. Ajuste ---------------------------------------------------------------
r4ss::run(dir = dir_base, exe = exe, skipfinished = FALSE)
base <- r4ss::SS_output(dir_base, verbose = FALSE, printstats = FALSE)

dq <- function(x) base$derived_quants[x, "Value"]
print(c(LogL      = base$likelihoods_used["TOTAL", "values"],
        gradiente = base$maximum_gradient_component,
        L50_com   = base$parameters["Size_inflection_COMERCIAL(1)", "Value"],
        F_2023    = dq("F_2023"),        # media ponderada por numeros, edades 1-3
        Fapical   = base$timeseries[base$timeseries$Yr == 2023, "F:_1"],
        BB0_2023  = dq("Bratio_2023")))

r4ss::SS_plots(base, dir = here("Fig"), printfolder = "r4ss_base", uncertainty = TRUE, forecastplot = FALSE, btarg = 0.4, minbthresh = 0.2)

# 2. Retrospectivo --------------------------------------------------------
# Cada peel parte de 3 valores iniciales de ln(R0); se guarda el de menor LogL
if (run_retro) {
  peels  <- paste0("retro", 0:-5)
  starts <- c(11.2, 11.8, 12.6)
  d <- new_dir("base_retro")
  sdirs <- sapply(starts, function(r0) {
    sd  <- new_dir(file.path("base_retro", paste0("start_", r0)))
    ctl <- readLines(file.path(sd, "control.ss"))
    i   <- grep("# SR_LN(R0)", ctl, fixed = TRUE)
    stopifnot(length(i) == 1)
    ctl[i] <- sub("^(\\s*\\S+\\s+\\S+\\s+)\\S+", paste0("\\1", r0), ctl[i])
    writeLines(ctl, file.path(sd, "control.ss"))
    r4ss::retro(dir = sd, years = 0:-5, exe = exe, skipfinished = FALSE, verbose = FALSE)
    sd
  })
  get_ll <- function(f) {
    if (!file.exists(f)) return(NA)
    x <- grep("^total_LogL", readLines(f, warn = FALSE), value = TRUE)
    as.numeric(sub("total_LogL: *", "", x[1]))
  }
  ll <- sapply(sdirs, function(s) sapply(file.path(s, "retrospectives", peels, "Report.sso"), get_ll))
  dimnames(ll) <- list(peels, starts)
  print(round(ll, 2))
  dir.create(file.path(d, "retrospectives"), showWarnings = FALSE)
  for (p in peels) {
    best <- file.path(sdirs[which.min(ll[p, ])], "retrospectives", p)
    out  <- file.path(d, "retrospectives", p)
    dir.create(out, showWarnings = FALSE)
    file.copy(list.files(best, full.names = TRUE), out, overwrite = TRUE)
  }
  rs <- r4ss::SSsummarize(r4ss::SSgetoutput(dirvec = file.path(d, "retrospectives", peels),
                                verbose = FALSE), verbose = FALSE)
  print(unlist(r4ss::SSmohnsrho(rs, endyrvec = 2023:2018, startyr = 2004, verbose = FALSE)[
    c("AFSC_Hurtado_SSB", "AFSC_Hurtado_F", "AFSC_Hurtado_Bratio")]))
}

# 3. Perfil de R0 ---------------------------------------------------------
if (run_profile) {
  d <- new_dir("base_profile_R0")
  unlink(file.path(d, "profile_R0.csv"))
  file.copy(file.path(d, "control.ss"), file.path(d, "control_modified.ss"), overwrite = TRUE)
  st <- r4ss::SS_readstarter(file.path(d, "starter.ss"), verbose = FALSE)
  st$ctlfile <- "control_modified.ss"
  r4ss::SS_writestarter(st, dir = d, overwrite = TRUE, verbose = FALSE)
  prof <- r4ss::profile(dir = d, exe = exe, oldctlfile = "control.ss",
                  newctlfile = "control_modified.ss", string = "SR_LN(R0)",
                  profilevec = seq(11, 13, 0.2), skipfinished = FALSE)
  print(prof[, intersect(c("Value", "converged", "TOTAL", "Survey", "Length_comp"), names(prof))])
  write.csv(prof, file.path(d, "profile_R0.csv"), row.names = FALSE)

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
}

# 4. Jitter ---------------------------------------------------------------
if (run_jitter) {
  d <- new_dir("base_jitter")
  unlink(file.path(d, "jitter_LogL.csv"))     # evita graficar un jitter viejo si este se corta
  jit <- r4ss::jitter(dir = d, Njitter = n_jitter, jitter_fraction = 0.1, exe = exe,
                skipfinished = FALSE)
  print(table(round(jit, 1), useNA = "ifany"))
  write.csv(data.frame(run = seq_along(jit), LogL = jit),
            file.path(d, "jitter_LogL.csv"), row.names = FALSE)

  jd <- data.frame(run = seq_along(jit), LogL = as.numeric(jit))
  save_fig(ggplot(jd[!is.na(jd$LogL), ], aes(run, LogL)) +
             geom_point() +
             geom_hline(yintercept = base$likelihoods_used["TOTAL", "values"],
                        colour = "red") +
             labs(x = "Jitter run", y = "Negative log-likelihood") + theme_bw(),
           "base_jitter.png")
}
