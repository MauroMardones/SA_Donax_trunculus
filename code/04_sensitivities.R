# 04_sensitivities.R: robustez del efecto de la MCRS a los supuestos del modelo base.
# Cada caso: 3 ajustes con distinto ln(R0) inicial, se elige el de menor LogL,
# y desde ese se proyectan las 5 MCRS con el reclutamiento medio 2004-2023.
library(here)
library(ggplot2)

exe       <- here("executable", "ss3_opt_osx_arm64")
dir_base  <- here("EM", "base")
dir_sens  <- here("EM", "sens")
mcrs      <- 22:26
starts    <- c(11.4, 12, 12.8)
F_years   <- 2021:2023
stopifnot(file.exists(exe), file.exists(file.path(dir_base, "control.ss")))

# Edicion de archivos ------------------------------------------------------
rd  <- function(f) readLines(file.path(dir_base, f), warn = FALSE)
sub1 <- function(x, pattern, replacement) {
  i <- grep(pattern, x, perl = TRUE)
  if (length(i) != 1) stop("Patron encontrado ", length(i), " veces: ", pattern)
  x[i] <- sub(pattern, replacement, x[i], perl = TRUE)
  x
}
set_par <- function(ctl, label, value) {          # cambia INIT y PRIOR de una linea
  i <- grep(label, ctl, fixed = TRUE)
  stopifnot(length(i) == 1)
  p <- strsplit(sub("#.*", "", trimws(ctl[i])), "[ \t]+")[[1]]
  p[3:4] <- value
  ctl[i] <- paste(paste(p, collapse = " "), "#", label)
  ctl
}
# Bloques sobre la L50 comercial (o sobre la talla de retencion si hay descarte)
set_blocks <- function(ctl, blocks, values, retention = FALSE) {
  i <- grep("#_Nblock_Patterns", ctl)
  j <- grep("^2004 2016 2017 2023", ctl)
  stopifnot(length(i) == 1, length(j) == 1)
  ctl <- c(ctl[seq_len(i - 1)], "1 #_Nblock_Patterns", length(blocks),
           paste(unlist(blocks), collapse = " "), ctl[-seq_len(j)])
  ctl <- sub1(ctl, "^0 0 0 0 0 # autogen", "0 0 0 0 1 # autogen")
  lab <- if (retention) "# RET_P1" else "#SizeSel p1 COMERCIAL(1)"
  k <- grep(lab, ctl, fixed = TRUE)
  stopifnot(length(k) == 1)
  p <- strsplit(sub("#.*", "", trimws(ctl[k])), "[ \t]+")[[1]]
  p[13:14] <- c(1, 2)
  ctl[k] <- paste(paste(p, collapse = " "), lab)
  i <- grep("^#_no timevary selex parameters", ctl)
  stopifnot(length(i) == 1)
  c(ctl[seq_len(i - 1)], sprintf("0.02 6 %.5f %.5f 0.5 0 -4", values, values), ctl[-seq_len(i)])
}
# Retencion tras el cribado, con mortalidad de descarte m. El rastro retiene desde ~15 mm (supuesto)
add_discard <- function(inp, m, gear = 1.5) {
  ctl <- sub1(inp$ctl, "^1 0 0 0 # 1 logistic", "1 2 0 0 # 1 logistic")
  a <- grep("#SizeSel p1 COMERCIAL(1)", ctl, fixed = TRUE)
  b <- grep("#SizeSel p2 COMERCIAL(1)", ctl, fixed = TRUE)
  stopifnot(length(a) == 1, length(b) == 1, b == a + 1)
  z <- " 0 0 0 0 0 0 0"
  ctl <- c(ctl[seq_len(a - 1)],
           paste0("0.02 4 ", gear, " ", gear, " 0.5 0 -4", z), paste0("0.01 4 0.3 0.3 0.5 0 -4", z),
           paste0("0.02 6 2.5 2.5 0.5 0 2", z, " # RET_P1"), paste0("0.005 1 0.08 0.08 0.5 0 3", z),
           paste0("-10 20 10 10 0.5 0 -4", z), paste0("-3 3 0 0 0.5 0 -4", z),
           paste0("-10 10 -5 -5 0.5 0 -4", z), paste0("0.001 4 0.1 0.1 0.5 0 -4", z),
           paste0("0 1 ", m, " ", m, " 0.5 0 -4", z), paste0("-3 3 0 0 0.5 0 -4", z),
           ctl[-seq_len(b)])
  dat <- inp$dat
  i <- grep("^20[0-9]{2}[ \t]+[0-9]+[ \t]+1[ \t]+0[ \t]+0[ \t]+50[ \t]", dat)
  stopifnot(length(i) == 10)
  dat[i] <- sub("^(20[0-9]{2}[ \t]+[0-9]+[ \t]+1[ \t]+0[ \t]+)0", "\\12", dat[i])
  list(dat = dat, ctl = ctl)
}
catch_lines <- function(dat, yr) {
  end <- grep("^-9999 0 0 0 0", dat)[1]           # fin de la tabla de captura
  i   <- grep(paste0("^", yr, "[ \t]+1[ \t]+1[ \t]+[0-9.]+[ \t]+0\\.[0-9]+"), dat)
  i[i < end]
}
catch_se <- function(inp, se) {                   # error (log) de los desembarques
  i <- catch_lines(inp$dat, "(20[0-9]{2}|-999)")
  stopifnot(length(i) == 21)
  inp$dat[i] <- sub("0\\.[0-9]+[ \t]*$", se, inp$dat[i])
  inp
}
scale_catch <- function(inp, years, k) {
  i <- catch_lines(inp$dat, "20[0-9]{2}")
  stopifnot(length(i) == 20)
  for (j in i) {
    p <- strsplit(trimws(inp$dat[j]), "[ \t]+")[[1]]
    if (as.numeric(p[1]) %in% years) p[4] <- as.numeric(p[4]) * k
    inp$dat[j] <- paste(p, collapse = "\t")
  }
  inp
}
ctl_case <- function(label, value) function(x) { x$ctl <- set_par(x$ctl, label, value); x }
LINF <- "L_at_Amax_Fem_GP_1"; M <- "NatM_uniform_Fem_GP_1"; H <- "SR_BH_steep"

cases <- list(
  "Base model"                         = list(edit = identity),
  "Linf = 40 mm"                       = list(edit = ctl_case(LINF, 4.0)),
  "Linf = 35 mm"                       = list(edit = ctl_case(LINF, 3.5)),
  "M = 0.99"                           = list(edit = ctl_case(M, 0.99)),
  "M = 1.12"                           = list(edit = ctl_case(M, 1.12)),
  "M = 1.38"                           = list(edit = ctl_case(M, 1.38)),
  "Steepness = 0.65"                   = list(edit = ctl_case(H, 0.65)),
  "Steepness = 0.90"                   = list(edit = ctl_case(H, 0.90)),
  "Discard mortality = 10%"            = list(edit = function(x) add_discard(x, 0.1), ret = TRUE),
  "Discard mortality = 30%"            = list(edit = function(x) add_discard(x, 0.3), ret = TRUE),
  "Landings CV = 0.05"                 = list(edit = function(x) catch_se(x, "0.05")),
  "Landings 2004-2019 x 1.5"           = list(edit = function(x) scale_catch(x, 2004:2019, 1.5)),
  "30 mm selectivity until 2017"       = list(edit = identity, old = 3.0)
)

# Corridas -----------------------------------------------------------------
write_run <- function(d, dat, ctl, fore = rd("forecast.ss")) {
  dir.create(d, recursive = TRUE, showWarnings = FALSE)
  unlink(file.path(d, "Report.sso"))
  writeLines(dat, file.path(d, "data.ss"))
  writeLines(ctl, file.path(d, "control.ss"))
  writeLines(fore, file.path(d, "forecast.ss"))
  file.copy(file.path(dir_base, "starter.ss"), d, overwrite = TRUE)
  r4ss::run(dir = d, exe = exe, extras = "-nohess", skipfinished = FALSE, verbose = FALSE)
  f <- file.path(d, "Report.sso")
  if (!file.exists(f)) return(NULL)
  readLines(f, warn = FALSE)
}
val <- function(x, lab) {
  l <- x[startsWith(x, paste0(lab, " "))]
  if (!length(l)) return(NA_real_)
  as.numeric(strsplit(l[1], " +")[[1]][2])
}
par_val <- function(x, lab) {
  l <- grep(paste0("^[0-9]+ ", gsub("([()])", "\\\\\\1", lab), " "), x, value = TRUE)
  as.numeric(strsplit(l[1], " +")[[1]][3])
}
logl <- function(x) as.numeric(sub("total_LogL: *", "", grep("^total_LogL", x, value = TRUE)[1]))
grad <- function(x) as.numeric(strsplit(grep("^Convergence_Level", x, value = TRUE)[1], " +")[[1]][2])
apical <- function(x, years) {
  x   <- x[seq(grep("^TIME_SERIES report", x)[1], length(x))]
  col <- match("F:_1", strsplit(trimws(grep("^Area Yr", x, value = TRUE)[1]), " +")[[1]])
  tk  <- strsplit(trimws(x[grepl(paste0("^1 (", paste(years, collapse = "|"), ") TIME "), x)]), " +")
  mean(as.numeric(sapply(tk, `[`, col)))
}
fore_file <- function(Fapical) {
  x <- rd("forecast.ss")
  x <- sub1(x, "^3 # Forecast: -1", "5 # Forecast: -1")
  x <- sub1(x, "^0\\.2 # Fmult", sprintf("%.5f # Fmult", Fapical))
  x <- sub1(x, "^ *0 0 0 0 -999 0", "0 0 0 0 2004 2023")
  x <- sub1(x, "^0 # Forecast selectivity", "1 # Forecast selectivity")
  x <- sub1(x, "^1 # Control rule method", "0 # Control rule method")
  sub1(x, "^0 #_Forecast recruitment", "3 #_Forecast recruitment")
}

run_case <- function(name) {
  message("== ", name)
  cs  <- cases[[name]]
  ret <- isTRUE(cs$ret)
  slug <- gsub("_+$", "", gsub("[^a-z0-9]+", "_", tolower(name)))
  inp <- cs$edit(list(dat = rd("data.ss"), ctl = rd("control.ss")))
  hist_ctl <- function(ctl) if (is.null(cs$old)) ctl else set_blocks(ctl, list(c(2004, 2017)), cs$old)

  best <- NULL
  for (r0 in starts) {
    ctl <- set_par(inp$ctl, "SR_LN(R0)", inp0 <- c(r0, 20))
    rep <- write_run(file.path(dir_sens, slug, paste0("fit_", r0)), inp$dat, hist_ctl(ctl))
    if (is.null(rep) || is.na(logl(rep)) || grad(rep) > 0.05) next
    if (is.null(best) || logl(rep) < best$ll) best <- list(ll = logl(rep), rep = rep, ctl = ctl)
  }
  if (is.null(best)) { warning("Sin convergencia: ", name); return(NULL) }

  x   <- best$rep
  L50 <- par_val(x, if (ret) "Retain_L_infl_COMERCIAL(1)" else "Size_inflection_COMERCIAL(1)")
  fc  <- fore_file(apical(x, F_years))
  out <- do.call(rbind, lapply(mcrs, function(m) {
    v   <- L50 + (m - 25) / 10
    ctl <- if (is.null(cs$old)) set_blocks(best$ctl, list(c(2024, 2033)), v, ret) else
      set_blocks(best$ctl, list(c(2004, 2017), c(2024, 2033)), c(cs$old, v))
    y <- write_run(file.path(dir_sens, slug, paste0("mcrs_", m)), inp$dat, ctl, fc)
    if (is.null(y)) return(NULL)
    ct <- if (ret) val(y, "ForeCatchret_2033") else val(y, "ForeCatch_2033")
    data.frame(case = name, MCRS = m, dLL = logl(y) - best$ll,
               SSB = val(y, "SSB_2033"), BB0 = val(y, "Bratio_2033"), Catch = ct)
  }))
  if (is.null(out) || any(is.na(out$SSB))) warning("Proyecciones incompletas: ", name)
  if (max(abs(out$dLL)) > 0.05) warning("El ajuste historico cambio entre proyecciones: ", name)
  cbind(out, LogL = best$ll, F_2023 = val(x, "F_2023"), BB0_2023 = val(x, "Bratio_2023"),
        BBMSY_2023 = val(x, "SSB_2023") / val(x, "SSB_MSY"), L50 = L50 * 10)
}

sens <- do.call(rbind, lapply(names(cases), run_case))
ref  <- sens[sens$MCRS == 25, ]
i    <- match(sens$case, ref$case)
sens$SSB_change   <- 100 * (sens$SSB / ref$SSB[i] - 1)
sens$Catch_change <- 100 * (sens$Catch / ref$Catch[i] - 1)
write.csv(sens, file.path(dir_sens, "sensitivities.csv"), row.names = FALSE)

print(ref[, c("case", "LogL", "L50", "F_2023", "BB0_2023", "BBMSY_2023", "BB0", "dLL")],
      digits = 3, row.names = FALSE)

# Mapa de calor de robustez ------------------------------------------------
lv <- rev(names(cases))
hm <- rbind(data.frame(sens[, c("case", "MCRS")], var = "Spawning biomass", chg = sens$SSB_change),
            data.frame(sens[, c("case", "MCRS")], var = "Catch", chg = sens$Catch_change))
hm      <- hm[hm$MCRS != 25, ]
hm$case <- factor(hm$case, levels = lv)
hm$var  <- factor(hm$var, levels = c("Spawning biomass", "Catch"))
g <- ggplot(hm, aes(factor(MCRS), case, fill = pmax(pmin(chg, 80), -80))) +
  geom_tile(colour = "white", linewidth = 0.8) +
  geom_text(aes(label = ifelse(abs(chg) < 0.5, "0", sprintf("%+.0f", chg)), colour = abs(chg) > 50),
            size = 3.2, show.legend = FALSE) +
  scale_colour_manual(values = c("FALSE" = "grey20", "TRUE" = "white")) +
  scale_fill_gradient2(low = "#B5421A", mid = "#F0F0EE", high = "#0B4F94", midpoint = 0,
                       limits = c(-80, 80), name = "Change relative to 25 mm in 2033 (%)",
                       guide = guide_colourbar(barwidth = 12)) +
  facet_wrap(~var) +
  labs(x = "MCRS (mm)", y = NULL) +
  theme_bw(base_size = 11) +
  theme(panel.grid = element_blank(), strip.background = element_rect(fill = "grey95"),
        legend.position = "bottom")
ggsave(here("Fig", "sens_heatmap.png"), g, width = 8.5, height = 5.5, dpi = 300)

# Estado del stock en 2023 segun cada supuesto ------------------------------
st <- rbind(data.frame(case = ref$case, var = "B/B0 in 2023", x = ref$BB0_2023),
            data.frame(case = ref$case, var = "F in 2023 (ages 1-3)", x = ref$F_2023))
st$case <- factor(st$case, levels = lv)
g2 <- ggplot(st, aes(x, case)) +
  geom_segment(aes(x = 0, xend = x, yend = case), colour = "grey75") +
  geom_point(aes(fill = case == "Base model"), shape = 21, size = 3, show.legend = FALSE) +
  scale_fill_manual(values = c("FALSE" = "#cccccc", "TRUE" = "#ca0020")) +
  facet_wrap(~var, scales = "free_x") + expand_limits(x = 0) +
  labs(x = NULL, y = NULL) +
  theme_bw(base_size = 11) + theme(strip.background = element_rect(fill = "grey95"))
ggsave(here("Fig", "sens_status_2023.png"), g2, width = 8.5, height = 4.5, dpi = 300)
