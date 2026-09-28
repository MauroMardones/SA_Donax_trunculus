# ------------------------------------------------------------
# Numbers and biomass through time - Donax trunculus (SS3)
# ------------------------------------------------------------
library(r4ss)
library(dplyr)
library(tidyr)
library(ggplot2)
library(here)

# Scenarios
scen <- c(s0 = "22 mm", s1 = "23 mm", s2 = "24 mm", s3 = "25 mm", s4 = "26 mm")
dirs <- here::here("EM", names(scen))

# Read all models
mods <- lapply(dirs, SS_output,
               verbose = FALSE, printstats = FALSE,
               covar = TRUE, forecast = FALSE)
names(mods) <- names(scen)

# ---- Extraction function ----
get_nb <- function(rep, sc) {
  
  yrs <- rep$startyr:rep$endyr
  
  # 1) Total numbers (all ages), beginning of year
  age_cols <- as.character(0:rep$accuage)
  n_tot <- rep$natage %>%
    filter(`Beg/Mid` == "B", Era == "TIME", Yr %in% yrs) %>%
    mutate(N_total = rowSums(across(all_of(age_cols)))) %>%
    group_by(Yr) %>%
    summarise(N_total = sum(N_total), .groups = "drop")
  
  # 2) Biomass and age 1+ numbers from timeseries
  ts <- rep$timeseries %>%
    filter(Era == "TIME", Yr %in% yrs) %>%
    transmute(Yr,
              B_total = Bio_all,     # t
              B_1plus = Bio_smry,    # t (age 1+)
              SSB     = SpawnBio,    # t
              N_1plus = .[[grep("^SmryNum", names(.))[1]]],
              Recruit = Recruit_0)
  
  # 3) SSB with asymptotic SD
  ssb_sd <- rep$derived_quants %>%
    filter(grepl("^SSB_\\d{4}$", Label)) %>%
    transmute(Yr = as.integer(sub("SSB_", "", Label)),
              SSB_sd = StdDev) %>%
    filter(Yr %in% yrs)
  
  n_tot %>%
    left_join(ts, by = "Yr") %>%
    left_join(ssb_sd, by = "Yr") %>%
    mutate(Scenario = sc,
           MCRS     = scen[sc],
           # thousands of individuals -> millions
           N_total_mill = N_total / 1000,
           N_1plus_mill = N_1plus / 1000,
           Recruit_mill = Recruit / 1000)
}

nb <- bind_rows(lapply(names(mods), function(s) get_nb(mods[[s]], s)))

# ---- Summary table ----
tab <- nb %>%
  select(Scenario, MCRS, Yr, N_total_mill, N_1plus_mill,
         Recruit_mill, B_total, B_1plus, SSB, SSB_sd)

print(tab %>% filter(Scenario == "s3"), n = Inf)

write.csv(tab, here::here("outputs", "numbers_biomass_by_year.csv"),
          row.names = FALSE)

# ---- Plots ----
nb_long <- nb %>%
  select(Scenario, Yr,
         `Total numbers (millions)` = N_total_mill,
         `Total biomass (t)`        = B_total,
         `Age 1+ biomass (t)`       = B_1plus,
         `SSB (t)`                  = SSB) %>%
  pivot_longer(-c(Scenario, Yr), names_to = "var", values_to = "value")

ggplot(nb_long, aes(Yr, value, colour = Scenario, linewidth = Scenario)) +
  geom_line() +
  facet_wrap(~ var, scales = "free_y", ncol = 2) +
  scale_colour_manual(values = c(s0 = "black", s1 = "grey70", s2 = "grey50",
                                 s3 = "#C8102E", s4 = "grey30")) +
  scale_linewidth_manual(values = c(s0 = .6, s1 = .6, s2 = .6, s3 = 1.2, s4 = .6)) +
  scale_x_continuous(breaks = seq(2004, 2023, 2)) +
  labs(x = NULL, y = NULL) +
  theme_bw() +
  theme(axis.text.x = element_text(angle = 90, vjust = .5),
        legend.position = "bottom")

# SSB +/- 1.96 SD, reference model only
ggplot(filter(nb, Scenario == "s3"), aes(Yr, SSB)) +
  geom_ribbon(aes(ymin = SSB - 1.96 * SSB_sd, ymax = SSB + 1.96 * SSB_sd),
              fill = "#C8102E", alpha = .2) +
  geom_line(colour = "#C8102E", linewidth = 1) +
  labs(x = NULL, y = "SSB (t)", title = "s3 (MCRS = 25 mm)") +
  theme_bw()


# ------------------------------------------------------------
# Numbers- and biomass-at-age through time, by scenario
# ------------------------------------------------------------

get_at_age <- function(rep, sc) {
  
  yrs      <- rep$startyr:rep$endyr
  age_cols <- as.character(0:rep$accuage)
  
  # --- Numbers at age (beginning of year) ---
  n_age <- rep$natage %>%
    filter(`Beg/Mid` == "B", Era == "TIME", Yr %in% yrs) %>%
    select(Yr, all_of(age_cols)) %>%
    pivot_longer(-Yr, names_to = "Age", values_to = "N") %>%
    group_by(Yr, Age) %>%
    summarise(N = sum(N), .groups = "drop")
  
  # --- Biomass at age ---
  if (!is.null(rep$batage) && nrow(rep$batage) > 0) {
    b_age <- rep$batage %>%
      filter(`Beg/Mid` == "B", Era == "TIME", Yr %in% yrs) %>%
      select(Yr, all_of(age_cols)) %>%
      pivot_longer(-Yr, names_to = "Age", values_to = "B") %>%
      group_by(Yr, Age) %>%
      summarise(B = sum(B), .groups = "drop")
  } else {
    # fallback: N x beginning-of-year weight-at-age (kg -> t with N in 1000s)
    wt <- rep$endgrowth %>%
      filter(Seas == 1) %>%
      transmute(Age = as.character(Age_Beg), Wt = Wt_Beg)
    b_age <- n_age %>%
      left_join(wt, by = "Age") %>%
      transmute(Yr, Age, B = N * Wt)
  }
  
  n_age %>%
    left_join(b_age, by = c("Yr", "Age")) %>%
    mutate(Age      = factor(as.integer(Age)),
           Scenario = sc,
           Panel    = paste0(sc, " (", scen[sc], ")"),
           N_mill   = N / 1000)          # thousands -> millions
}

at_age <- bind_rows(lapply(names(mods), function(s) get_at_age(mods[[s]], s)))

# Panel order s0 ... s4
at_age$Panel <- factor(at_age$Panel,
                       levels = paste0(names(scen), " (", scen, ")"))

write.csv(at_age, here::here("outputs", "numbers_biomass_at_age.csv"),
          row.names = FALSE)

# Quick check: sum over ages must match totals from the previous block
chk <- at_age %>%
  group_by(Scenario, Yr) %>%
  summarise(N_sum = sum(N_mill), B_sum = sum(B), .groups = "drop") %>%
  left_join(select(nb, Scenario, Yr, N_total_mill, B_total),
            by = c("Scenario", "Yr"))
summary(chk$B_sum - chk$B_total)      # should be ~0

# ---- Common palette for ages ----
n_ages   <- nlevels(at_age$Age)
age_pal  <- colorRampPalette(c("#FDE0C5", "#E8743B", "#C8102E", "#5B0A14"))(n_ages)

# ---- Figure 1: numbers at age ----
p_n <- ggplot(at_age, aes(Yr, N_mill, fill = Age)) +
  geom_col(width = .85) +
  facet_wrap(~ Panel, ncol = 1, scales = "free_y") +
  scale_fill_manual(values = age_pal, name = "Age (yr)") +
  scale_x_continuous(breaks = seq(2004, 2023, 1)) +
  labs(x = NULL, y = "Numbers (millions)") +
  theme_bw() +
  theme(axis.text.x = element_text(angle = 90, vjust = .5),
        legend.position = "right",
        strip.background = element_rect(fill = "grey95"))

# ---- Figure 2: biomass at age ----
p_b <- ggplot(at_age, aes(Yr, B, fill = Age)) +
  geom_col(width = .85) +
  facet_wrap(~ Panel, ncol = 1, scales = "free_y") +
  scale_fill_manual(values = age_pal, name = "Age (yr)") +
  scale_x_continuous(breaks = seq(2004, 2023, 1)) +
  labs(x = NULL, y = "Biomass (t)") +
  theme_bw() +
  theme(axis.text.x = element_text(angle = 90, vjust = .5),
        legend.position = "right",
        strip.background = element_rect(fill = "grey95"))

p_n
p_b

ggsave(here::here("Fig", "N_at_age_scenarios.jpeg"), p_n,
       width = 7, height = 11, dpi = 300)
ggsave(here::here("Fig", "B_at_age_scenarios.jpeg"), p_b,
       width = 7, height = 11, dpi = 300)




# ------------------------------------------------------------
# Numbers and biomass by age (aggregated over years), by scenario
# ------------------------------------------------------------

by_age <- at_age %>%
  group_by(Scenario, Panel, Age) %>%
  summarise(N_mean = mean(N_mill), N_sd = sd(N_mill),
            N_min  = min(N_mill),  N_max = max(N_mill),
            B_mean = mean(B),      B_sd = sd(B),
            B_min  = min(B),       B_max = max(B),
            .groups = "drop") %>%
  group_by(Scenario) %>%
  mutate(N_prop = N_mean / sum(N_mean),   # share of each age
         B_prop = B_mean / sum(B_mean)) %>%
  ungroup()

print(by_age, n = Inf)
write.csv(by_age, here::here("outputs", "numbers_biomass_by_age.csv"),
          row.names = FALSE)

# ---- Figure: numbers by age ----
p_nage <- ggplot(by_age, aes(Age, N_mean)) +
  geom_col(aes(fill = Scenario == "s3"), width = .7) +
  geom_errorbar(aes(ymin = pmax(N_mean - N_sd, 0), ymax = N_mean + N_sd),
                width = .2) +
  facet_wrap(~ Panel, nrow = 1) +
  scale_fill_manual(values = c(`TRUE` = "#C8102E", `FALSE` = "grey55"),
                    guide = "none") +
  labs(x = "Age (yr)", y = "Mean numbers 2004–2023 (millions)") +
  theme_bw() +
  theme(strip.background = element_rect(fill = "grey95"))

# ---- Figure: biomass by age ----
p_bage <- ggplot(by_age, aes(Age, B_mean)) +
  geom_col(aes(fill = Scenario == "s3"), width = .7) +
  geom_errorbar(aes(ymin = pmax(B_mean - B_sd, 0), ymax = B_mean + B_sd),
                width = .2) +
  facet_wrap(~ Panel, nrow = 1) +
  scale_fill_manual(values = c(`TRUE` = "#C8102E", `FALSE` = "grey55"),
                    guide = "none") +
  labs(x = "Age (yr)", y = "Mean biomass 2004–2023 (t)") +
  theme_bw() +
  theme(strip.background = element_rect(fill = "grey95"))

p_nage
p_bage

ggsave(here::here("Fig", "N_by_age_scenarios.jpeg"), p_nage,
       width = 12, height = 3.5, dpi = 300)
ggsave(here::here("Fig", "B_by_age_scenarios.jpeg"), p_bage,
       width = 12, height = 3.5, dpi = 300)



# ------------------------------------------------------------
# Numbers and biomass by age (over 2004–2023) - lines + ribbon
# ------------------------------------------------------------

by_age <- at_age %>%
  mutate(Age = as.integer(as.character(Age))) %>%
  group_by(Scenario, Panel, Age) %>%
  summarise(N_mean = mean(N_mill),
            N_lo   = quantile(N_mill, .10),
            N_hi   = quantile(N_mill, .90),
            B_mean = mean(B),
            B_lo   = quantile(B, .10),
            B_hi   = quantile(B, .90),
            .groups = "drop")

write.csv(by_age, here::here("outputs", "numbers_biomass_by_age.csv"),
          row.names = FALSE)

col_scen <- c(s0 = "black", s1 = "grey70", s2 = "grey50",
              s3 = "#C8102E", s4 = "grey30")

# ---- Numbers by age ----
p_nage <- ggplot(by_age, aes(Age, N_mean, colour = Scenario, fill = Scenario)) +
  geom_ribbon(aes(ymin = N_lo, ymax = N_hi), alpha = .25, colour = NA) +
  geom_line(linewidth = 1) +
  geom_point(size = 1.8) +
  facet_wrap(~ Panel, nrow = 1) +
  scale_colour_manual(values = col_scen, guide = "none") +
  scale_fill_manual(values = col_scen, guide = "none") +
  scale_x_continuous(breaks = unique(by_age$Age)) +
  labs(x = "Age (yr)", y = "Numbers (millions)") +
  theme_bw() +
  theme(strip.background = element_rect(fill = "grey95"))

# ---- Biomass by age ----
p_bage <- ggplot(by_age, aes(Age, B_mean, colour = Scenario, fill = Scenario)) +
  geom_ribbon(aes(ymin = B_lo, ymax = B_hi), alpha = .25, colour = NA) +
  geom_line(linewidth = 1) +
  geom_point(size = 1.8) +
  facet_wrap(~ Panel, nrow = 1) +
  scale_colour_manual(values = col_scen, guide = "none") +
  scale_fill_manual(values = col_scen, guide = "none") +
  scale_x_continuous(breaks = unique(by_age$Age)) +
  labs(x = "Age (yr)", y = "Biomass (t)") +
  theme_bw() +
  theme(strip.background = element_rect(fill = "grey95"))



ggsave(here::here("Fig", "N_by_age_scenarios.jpeg"), p_nage,
       width = 12, height = 3.5, dpi = 300)
ggsave(here::here("Fig", "B_by_age_scenarios.jpeg"), p_bage,
       width = 12, height = 3.5, dpi = 300)


# ------------------------------------------------------------
# Numbers and biomass by age (2004–2023) - single combined plot
# ------------------------------------------------------------

by_age_long <- at_age %>%
  mutate(Age = as.integer(as.character(Age))) %>%
  select(Scenario, Panel, Yr, Age,
         `Numbers (millions)` = N_mill,
         `Biomass (t)`        = B) %>%
  pivot_longer(c(`Numbers (millions)`, `Biomass (t)`),
               names_to = "Var", values_to = "value") %>%
  group_by(Scenario, Panel, Var, Age) %>%
  summarise(mean = mean(value),
            lo   = quantile(value, .10),
            hi   = quantile(value, .90),
            .groups = "drop") %>%
  mutate(Var = factor(Var, levels = c("Numbers (millions)", "Biomass (t)")))

write.csv(by_age_long, here::here("outputs", "numbers_biomass_by_age.csv"),
          row.names = FALSE)

col_scen <- c(s0 = "black", s1 = "grey70", s2 = "grey50",
              s3 = "#C8102E", s4 = "grey30")

p_age <- ggplot(by_age_long,
                aes(Age, mean, colour = Scenario, fill = Scenario)) +
  geom_ribbon(aes(ymin = lo, ymax = hi), alpha = .25, colour = NA) +
  geom_line(linewidth = 1) +
  geom_point(size = 1.8) +
  facet_grid(Var ~ Panel, scales = "free_y", switch = "y") +
  scale_colour_manual(values = col_scen, guide = "none") +
  scale_fill_manual(values = col_scen, guide = "none") +
  scale_x_continuous(breaks = unique(by_age_long$Age)) +
  labs(x = "Age (yr)", y = NULL) +
  theme_bw() +
  theme(strip.background   = element_rect(fill = "grey95"),
        strip.placement    = "outside",
        strip.text.y.left  = element_text(angle = 90))

p_age

ggsave(here::here("Fig", "N_B_by_age_scenarios.jpeg"), p_age,
       width = 12, height = 6, dpi = 300)