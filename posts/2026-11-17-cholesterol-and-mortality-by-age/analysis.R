library(tidyverse)
library(survival)
library(splines)

raw <- tidytuesdayR::tt_load("2026-11-17")$cholesterol_mortality %>%
  mutate(
    sex = factor(sex),
    cycle = as.character(cycle),
    design_stratum = interaction(cycle, strata, drop = TRUE),
    time = followup_months + 0.5
  )
stopifnot(
  !anyDuplicated(raw$seqn),
  all(raw$followup_months >= 0),
  all(raw$died %in% 0:1),
  all(raw$survey_weight > 0)
)

build_design <- function(rows) {
  survey::svydesign(
    ids = ~psu,
    strata = ~design_stratum,
    weights = ~weight,
    nest = TRUE,
    data = rows
  )
}
primary_rows <- raw %>%
  filter(cycle >= "2003-2004") %>%
  mutate(weight = survey_weight / 8)
primary <- subset(
  build_design(primary_rows),
  between(age, 40, 79) & !is.na(total_chol)
)
stopifnot(
  nrow(primary$variables) == 23915L,
  sum(primary$variables$died) == 3175
)

read_early_weights <- function(year, file) {
  url <- sprintf(
    "https://wwwn.cdc.gov/Nchs/Data/Nhanes/Public/%s/DataFiles/%s.XPT",
    year,
    file
  )
  local <- tempfile(fileext = ".xpt")
  on.exit(unlink(local))
  download.file(url, local, mode = "wb", quiet = TRUE)
  haven::read_xpt(local, col_select = c(SEQN, WTMEC4YR, SDMVSTRA, SDMVPSU)) %>%
    transmute(
      seqn = SEQN,
      weight4 = WTMEC4YR,
      strata4 = SDMVSTRA,
      psu4 = SDMVPSU
    )
}
early_weights <- bind_rows(
  read_early_weights(1999, "DEMO"),
  read_early_weights(2001, "DEMO_B")
)
full_rows <- raw %>%
  left_join(early_weights, by = "seqn", relationship = "one-to-one")
stopifnot(with(
  filter(full_rows, cycle < "2003-2004"),
  all(weight4 > 0 & strata4 == strata & psu4 == psu)
))
full_rows <- full_rows %>%
  mutate(
    weight = if_else(
      cycle < "2003-2004",
      weight4 * 4 / 20,
      survey_weight * 2 / 20
    ),
    # The special 1999–2002 design is pooled as one four-year block.
    design_stratum = interaction(
      if_else(cycle < "2003-2004", "1999-2002", as.character(cycle)),
      strata,
      drop = TRUE
    )
  )
full_span <- subset(
  build_design(full_rows),
  between(age, 40, 79) & !is.na(total_chol)
)
matched <- subset(primary, cycle < "2017-2018")
landmark <- update(subset(matched, followup_months > 24), time = time - 24)
first_five <- update(
  primary,
  time = pmin(time, 60),
  died = as.integer(died == 1 & followup_months < 60)
)
stopifnot(
  all(landmark$variables$time > 0),
  nrow(landmark$variables) == 20395L,
  sum(landmark$variables$died) == 2677
)

# Fixed knots keep the estimand comparable between the main and sensitivity fits.
chol_basis <- function(x) {
  ns(x, knots = c(175, 205, 235), Boundary.knots = c(110, 300))
}
age_basis <- function(x) {
  ns(x, knots = c(50, 60, 70), Boundary.knots = c(40, 79))
}
hdl_basis <- function(x) {
  ns(x, knots = c(44, 55, 67), Boundary.knots = c(25, 100))
}
non_hdl_basis <- function(x) {
  ns(x, knots = c(115, 145, 175), Boundary.knots = c(75, 245))
}
simple_chol <- function(x) {
  ns(x, knots = c(185, 225), Boundary.knots = c(110, 300))
}
simple_age <- function(x) ns(x, knots = 60, Boundary.knots = c(40, 79))
model_formula <- Surv(time, died) ~ chol_basis(total_chol) *
  age_basis(age) +
  sex +
  strata(cycle)
fit_model <- function(design, formula = model_formula) {
  fit <- survey::svycoxph(formula, design, x = TRUE, na.action = na.fail)
  stopifnot(
    all(is.finite(coef(fit))),
    all(is.finite(vcov(fit))),
    fit$degf.resid > 0
  )
  fit
}
main_fit <- fit_model(primary)
matched_fit <- fit_model(matched)
landmark_fit <- fit_model(landmark)
full_fit <- fit_model(full_span)
first_five_fit <- fit_model(first_five)
simple_fit <- fit_model(
  primary,
  Surv(time, died) ~ simple_chol(total_chol) *
    simple_age(age) +
    sex +
    strata(cycle)
)
interaction_test <- survey::regTermTest(
  main_fit,
  ~ chol_basis(total_chol):age_basis(age),
  df = main_fit$degf.resid
)

contrast_matrix <- function(fit, points, variable, reference) {
  baseline <- points
  baseline[[variable]] <- reference
  lhs <- model.matrix(fit, points)
  rhs <- model.matrix(fit, baseline)
  stopifnot(
    identical(colnames(lhs), names(coef(fit))),
    identical(colnames(rhs), colnames(lhs))
  )
  lhs - rhs
}
rows_at <- function(fit, age, variable, values) {
  observed <- fit$survey.design$variables
  crossing(age = age, value = values) %>%
    rename(!!variable := value) %>%
    mutate(sex = observed$sex[1], cycle = observed$cycle[1])
}
interval <- function(fit, delta) {
  estimate <- drop(delta %*% coef(fit))
  variance <- rowSums((delta %*% vcov(fit)) * delta)
  stopifnot(all(variance >= -1e-12))
  margin <- qt(0.975, fit$degf.resid) * sqrt(pmax(variance, 0))
  tibble(
    hr = exp(estimate),
    lower = exp(estimate - margin),
    upper = exp(estimate + margin)
  )
}
contrasts <- function(
  fit,
  age,
  values,
  variable = "total_chol",
  reference = 220
) {
  rows <- rows_at(fit, age, variable, values)
  bind_cols(
    select(rows, age, all_of(variable)),
    interval(fit, contrast_matrix(fit, rows, variable, reference))
  )
}
contrast_change <- function(fit, age1, age2, value) {
  at <- function(age) {
    contrast_matrix(
      fit,
      rows_at(fit, age, "total_chol", value),
      "total_chol",
      220
    )
  }
  interval(fit, at(age1) - at(age2))
}

ages <- c(45, 55, 65, 75)
main_points <- contrasts(main_fit, ages, c(130, 220, 280))
stopifnot(all(with(
  filter(main_points, total_chol == 220),
  hr == 1 & lower == 1 & upper == 1
)))
high_age_change <- contrast_change(main_fit, 55, 75, 280)
simple_high_65 <- contrasts(simple_fit, 65, 280)
sensitivity_points <- bind_rows(
  "2003–2018" = filter(main_points, total_chol != 220),
  "1999–2018, corrected weights" = contrasts(full_fit, ages, c(130, 280)),
  "2003–2018, first five years" = contrasts(first_five_fit, ages, c(130, 280)),
  "2003–2016, full follow-up" = contrasts(matched_fit, ages, c(130, 280)),
  "2003–2016, after month 24" = contrasts(landmark_fit, ages, c(130, 280)),
  .id = "analysis"
)
curves <- contrasts(main_fit, ages, seq(120, 290, by = 1))

lipid_design <- subset(primary, !is.na(hdl) & !is.na(non_hdl))
lipid_fit <- fit_model(
  lipid_design,
  Surv(time, died) ~ hdl_basis(hdl) +
    non_hdl_basis(non_hdl) +
    age_basis(age) +
    sex +
    strata(cycle)
)
lipid_points <- rows_at(lipid_fit, 60, "hdl", c(40, 55, 70, 80)) %>%
  mutate(non_hdl = 220 - hdl)
# Compare same-total profiles to HDL 55 / non-HDL 165, not just to fixed HDL.
lipid_ref <- lipid_points %>% mutate(hdl = 55, non_hdl = 165)
stopifnot(identical(
  colnames(model.matrix(lipid_fit, lipid_points)),
  names(coef(lipid_fit))
))
lipid_comparison <- bind_cols(
  select(lipid_points, hdl, non_hdl),
  interval(
    lipid_fit,
    model.matrix(lipid_fit, lipid_points) -
      model.matrix(lipid_fit, lipid_ref)
  )
)
