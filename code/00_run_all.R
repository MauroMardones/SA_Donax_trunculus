# 00_run_all.R: corre todo el analisis en orden. Correr en una sesion limpia de R (Session > Restart R)
library(here)

scripts <- c("01_run_base.R",             # ajuste, retrospectivo, perfil de R0, jitter
             "01b_figures_base.R",
             "02_projections.R",          # 5 MCRS x 2 supuestos de reclutamiento
             "02b_figures_projections.R",
             "03_figures_mcrs.R",
             "04_sensitivities.R",
             "05_bootstrap.R")
for (s in scripts) {
  t0 <- Sys.time()
  message("\n######## ", s, " ########")
  source(here("code", s), local = new.env())
  message("######## ", s, " listo en ", round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1), " min")
}
message("\nTODO LISTO")
