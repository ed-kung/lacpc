rm(list=ls())

library(dplyr)
library(yaml)
library(arrow)
library(MASS)
library(stargazer)
library(broom)
library(marginaleffects)
library(robomit)

LOCAL_CONFIG <- read_yaml("../../config.local.yaml")
LOCAL_PATH <- LOCAL_CONFIG["LOCAL_PATH"][[1]]
DATA_PATH <- LOCAL_CONFIG["DATA_PATH"][[1]]
INPUT_FILEPATH <- paste0(DATA_PATH, "/intermediate_data/cpc/twostage_logit_data.parquet")

# ---- Helper functions --------------------------------------------------------

# building formulas
build_fmla <- function(yvar, covars) {
  if (length(covars)>0) {
    covars_fmla <- paste(covars, collapse = " + ")
  }
  else {
    covars_fmla <- "1"
  }
  as.formula(paste(yvar, " ~ ", covars_fmla))
}

# extracting regression results
extract_reg <- function(reg, reg_name, null_LL) {
  # coefficients
  tidy_df <- tidy(reg)
  coef_df <- data.frame(
    regression_name = reg_name, 
    coef_name = tidy_df$term,
    estimate = tidy_df$estimate,
    serr = tidy_df$std.error
  )
  # stats
  stats_df <- data.frame(
    regression_name = reg_name,
    coef_name = c("num_obs", "pseudo_r2"),
    estimate = c(nobs(reg), 1 - as.numeric(logLik(reg))/null_LL),
    serr = NA_real_
  )
  return(rbind(coef_df, stats_df))
}


# ---- Data loading and cleaning -----------------------------------------------

df <- read_parquet(INPUT_FILEPATH)

df$cluster_fe0 <- df$cluster==0
df$cluster_fe1 <- df$cluster==1
df$cluster_fe2 <- df$cluster==2

df$attached <- 1 - df$approved


# ---- Setup variables ---------------------------------------------------------

project_type <- c("is_residential", "is_mixed_use", "is_nonresidential")
physical <- c("log_square_footage", "log_square_footage_missing", "height", "height_missing")
letters <- c("log2_support", "log2_oppose")
hearing <- c("agenda_order", "num_agenda_items", "is_consent_calendar")
atypicality <- c("atypicality")

cluster_fe <- c("cluster_fe1", "cluster_fe2")
sfx_fe <- grep("^sfx_grp_", names(df), value = TRUE)[-1]
cd_fe <- paste0("cd_", 1:15)
yr_fe <- paste0("yr_", 2019:2026)

keepvars <- c(
  project_type,
  c("log_square_footage", "height"),
  letters,
  hearing,
  atypicality
)


# ---- Run delay regressions ---------------------------------------------------


delay_null_LL <- as.numeric(logLik(glm(delayed ~ 1, data=df, family=binomial(link="logit"))))

r1 <- glm(
  build_fmla("delayed", c(project_type, physical, letters, hearing, atypicality, sfx_fe)),
  data=df, family=binomial(link="logit")
)
r2 <- glm(
  build_fmla("delayed", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe)),
  data=df, family=binomial(link="logit")
)
r3 <- glm(
  build_fmla("delayed", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, yr_fe)),
  data=df, family=binomial(link="logit")
)
r4 <- glm(
  build_fmla("delayed", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=df, family=binomial(link="logit")
)
r5 <- glm(
  build_fmla("delayed", c(project_type, physical, letters, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=df, family=binomial(link="logit")
)

stargazer(
  r1, r2, r3, r4, r5,
  type="text",
  keep=keepvars,
  add.lines=list(
    c("Suffix Group Dummies",      "Y", "Y", "Y", "Y", "Y"),
    c("Council District Dummies",  "N", "Y", "Y", "Y", "Y"),
    c("Year Dummies",              "N", "N", "Y", "Y", "Y"),
    c("Embedding Cluster Dummies", "N", "N", "N", "Y", "Y")
  )
)

coefs_df <- rbind(
  extract_reg(r1, "r1", delay_null_LL),
  extract_reg(r2, "r2", delay_null_LL),
  extract_reg(r3, "r3", delay_null_LL),
  extract_reg(r4, "r4", delay_null_LL),
  extract_reg(r5, "r5", delay_null_LL)
)

out_filename <- paste0(DATA_PATH, "/intermediate_data/cpc/twostage_delay_coefs.parquet")
write_parquet(coefs_df, out_filename)


# ---- Run delay marginal effects ----------------------------------------------
m4 <- avg_slopes(r4)
m4$regression_name <- "r4"
marginals_df <- m4
out_filename <- paste0(DATA_PATH, "/intermediate_data/cpc/twostage_delay_me.parquet")
write_parquet(marginals_df, out_filename)


 

# ---- Run attached regressions ---------------------------------------------

attach_null_LL <- as.numeric(logLik(glm(attached ~ 1, data=filter(df, delayed==0), family=binomial(link="logit"))))

r1 <- glm(
  build_fmla("attached", c(project_type, physical, letters, hearing, atypicality, sfx_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)
r2 <- glm(
  build_fmla("attached", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)
r3 <- glm(
  build_fmla("attached", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, yr_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)
r4 <- glm(
  build_fmla("attached", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)
r5 <- glm(
  build_fmla("attached", c(project_type, physical, letters, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)

stargazer(
  r1, r2, r3, r4, r5,
  type="text",
  keep=keepvars,
  add.lines=list(
    c("Suffix Group Dummies",      "Y", "Y", "Y", "Y", "Y"),
    c("Council District Dummies",  "N", "Y", "Y", "Y", "Y"),
    c("Year Dummies",              "N", "N", "Y", "Y", "Y"),
    c("Embedding Cluster Dummies", "N", "N", "N", "Y", "Y")
  )
)

coefs_df <- rbind(
  extract_reg(r1, "r1", attach_null_LL),
  extract_reg(r2, "r2", attach_null_LL),
  extract_reg(r3, "r3", attach_null_LL),
  extract_reg(r4, "r4", attach_null_LL),
  extract_reg(r5, "r5", attach_null_LL)
)

out_filename <- paste0(DATA_PATH, "/intermediate_data/cpc/twostage_attach_coefs.parquet")
write_parquet(coefs_df, out_filename)

# ---- Run attach marginal effects ----------------------------------------------
m4 <- avg_slopes(r4)
m4$regression_name <- "r4"
marginals_df <- m4
out_filename <- paste0(DATA_PATH, "/intermediate_data/cpc/twostage_attach_me.parquet")
write_parquet(marginals_df, out_filename)




# ---- COVID/Mayoral robustness check ------------------------------------------

delay_covid_null_LL <- as.numeric(logLik(glm(delayed~1, data=filter(df, covid==FALSE), family=binomial(link="logit"))))
delay_bass_null_LL <- as.numeric(logLik(glm(delayed~1, data=filter(df, bass==FALSE), family=binomial(link="logit"))))
attach_covid_null_LL <- as.numeric(logLik(glm(attached~1, data=filter(df, covid==FALSE & delayed==0), family=binomial(link="logit"))))
attach_bass_null_LL <- as.numeric(logLik(glm(attached~1, data=filter(df, bass==FALSE & delayed==0), family=binomial(link="logit"))))

r1 <- glm(
  build_fmla("delayed", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=df, family=binomial(link="logit")
)
r2 <- glm(
  build_fmla("delayed", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, cluster_fe)),
  data=filter(df, covid==FALSE), family=binomial(link="logit")
)
r3 <- glm(
  build_fmla("delayed", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, cluster_fe)),
  data=filter(df, bass==FALSE), family=binomial(link="logit")
)
r4 <- glm(
  build_fmla("attached", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)
r5 <- glm(
  build_fmla("attached", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, cluster_fe)),
  data=filter(df, covid==FALSE & delayed==0), family=binomial(link="logit")
)
r6 <- glm(
  build_fmla("attached", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, cluster_fe)),
  data=filter(df, bass==FALSE & delayed==0), family=binomial(link="logit")
)

stargazer(
  r1, r2, r3, r4, r5, r6,
  type="text",
  keep=keepvars,
  add.lines=list(
    c("Suffix Group Dummies",      "Y", "Y", "Y", "Y", "Y", "Y"),
    c("Council District Dummies",  "Y", "Y", "Y", "Y", "Y", "Y"),
    c("Year Dummies",              "N", "N", "N", "N", "N", "N"),
    c("Embedding Cluster Dummies", "Y", "Y", "Y", "Y", "Y", "Y")
  )
)

coefs_df <- rbind(
  extract_reg(r1, "r1", delay_null_LL),
  extract_reg(r2, "r2", delay_covid_null_LL),
  extract_reg(r3, "r3", delay_bass_null_LL),
  extract_reg(r4, "r4", attach_null_LL),
  extract_reg(r5, "r5", attach_covid_null_LL),
  extract_reg(r6, "r6", attach_bass_null_LL)
)

out_filename <- paste0(DATA_PATH, "/intermediate_data/cpc/twostage_rob_coefs.parquet")
write_parquet(coefs_df, out_filename)


# ---- Distance measure robustness checks --------------------------------------

df$atypicality <- df$euclidean
r1 <- glm(
  build_fmla("delayed", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=df, family=binomial(link="logit")
)
df$atypicality <- df$cosine_unnormed 
r2 <- glm(
  build_fmla("delayed", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=df, family=binomial(link="logit")
)
df$atypicality <- df$manhattan
r3 <- glm(
  build_fmla("delayed", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=df, family=binomial(link="logit")
)
df$atypicality <- df$euclidean
r4 <- glm(
  build_fmla("attached", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)
df$atypicality <- df$cosine_unnormed 
r5 <- glm(
  build_fmla("attached", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)
df$atypicality <- df$manhattan
r6 <- glm(
  build_fmla("attached", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)

stargazer(
  r1, r2, r3, r4, r5, r6,
  type="text",
  keep=keepvars,
  add.lines=list(
    c("Suffix Group Dummies",      "Y", "Y", "Y", "Y", "Y", "Y"),
    c("Council District Dummies",  "Y", "Y", "Y", "Y", "Y", "Y"),
    c("Year Dummies",              "Y", "Y", "Y", "Y", "Y", "Y"),
    c("Embedding Cluster Dummies", "Y", "Y", "Y", "Y", "Y", "Y")
  )
)

coefs_df <- rbind(
  extract_reg(r1, "r1", delay_null_LL),
  extract_reg(r2, "r2", delay_null_LL),
  extract_reg(r3, "r3", delay_null_LL),
  extract_reg(r4, "r4", attach_null_LL),
  extract_reg(r5, "r5", attach_null_LL),
  extract_reg(r6, "r6", attach_null_LL)
)

out_filename <- paste0(DATA_PATH, "/intermediate_data/cpc/twostage_distrob_coefs.parquet")
write_parquet(coefs_df, out_filename)


df$atypicality <- df$mahalanobis  # reset atypicality measure


# ---- Oster (2019) robustness check  ------------------------------------------

vars1 <- c(atypicality)
vars2 <- c(project_type, physical, letters, hearing, sfx_fe, cd_fe, yr_fe, cluster_fe)

short_reg_delay <- lm(build_fmla("delayed", vars1), data=df) # short reg delay
contr_reg_delay <- lm(build_fmla("delayed", c(vars1, vars2)), data=df)  # controlled reg delay
Rmax_delay <- min(1.3*summary(contr_reg_delay)$r.squared, 1)
odelta_delay <- o_delta(
  y="delayed", x="atypicality", con=paste0(vars2,collapse="+"), beta=0, 
  R2max=Rmax_delay, type="lm", data=df
)

short_reg_attach <- lm(build_fmla("attached", vars1), data=filter(df, delayed==0)) # short reg delay
contr_reg_attach <- lm(build_fmla("attached", c(vars1, vars2)), data=filter(df, delayed==0))  # controlled reg delay
Rmax_attach <- min(1.3*summary(contr_reg_attach)$r.squared, 1)
odelta_attach <- o_delta(
  y="attached", x="atypicality", con=paste0(vars2,collapse="+"), beta=0, 
  R2max=Rmax_delay, type="lm", data=filter(df, delayed==0)
)

odelta_df <- data.frame(
  type = c("delay", "attach"),
  odelta = c(odelta_delay[[1,2]], odelta_attach[[1,2]])
)

out_filename <- paste0(DATA_PATH, "/intermediate_data/cpc/twostage_odelta.parquet")
write_parquet(odelta_df, out_filename)




# ---- Interactions with times appeared ----------------------------------------

vars1 <- c("log2_support", "log2_oppose", "atypicality")
vars2 <- c("times_appeared")
for (v1 in vars1) {
  for (v2 in vars2) {
    df[[paste0(v1,"_X_",v2)]] <- df[[v1]] * df[[v2]]
  }
}
lettersX <- c("log2_support", paste0("log2_support_X_", vars2), "log2_oppose", paste0("log2_oppose_X_", vars2))
atypicalityX <- c("atypicality", paste0("atypicality_X_", vars2))

r1 <- glm(
  build_fmla("delayed", c(project_type, physical, lettersX, hearing, atypicalityX, "times_appeared", sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=df, family=binomial(link="logit")
)
r2 <- glm(
  build_fmla("attached", c(project_type, physical, lettersX, hearing, atypicalityX, "times_appeared", sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=filter(df,delayed==0), family=binomial(link="logit")
)

stargazer(
  r1, r2, type="text",
  keep=c(keepvars, lettersX, atypicalityX, "times_appeared")
)

coefs_df <- rbind(
  extract_reg(r1, "r1", delay_null_LL),
  extract_reg(r2, "r2", attach_null_LL)
)

out_filename <- paste0(DATA_PATH, "/intermediate_data/cpc/twostage_rehearing_coefs.parquet")
write_parquet(coefs_df, out_filename)




# ---- Interactions with incentive programs ------------------------------------

df$numIP <- df$sfx_DB + df$sfx_TOC + df$sfx_HCA + df$sfx_VHCA + df$sfx_PHP + df$sfx_SIP + df$sfx_PSH + df$sfx_PUB
df$sqrtIP <- sqrt(df$numIP)
df$anyIP <- (df$numIP>0)
sfx_fe_2 <- sfx_fe[sfx_fe != "sfx_grp_IP"]

vars1 <- c("log2_support", "log2_oppose", "atypicality")
vars2 <- c("anyIP", "numIP", "sqrtIP")

for (v1 in vars1) {
  for (v2 in vars2) {
    df[[paste0(v1,"_X_",v2)]] <- df[[v1]] * df[[v2]]
  }
}
letters_anyIP <- c("log2_support", paste0("log2_support_X_", "anyIP"), "log2_oppose", paste0("log2_oppose_X_", "anyIP"))
letters_numIP <- c("log2_support", paste0("log2_support_X_", "numIP"), "log2_oppose", paste0("log2_oppose_X_", "numIP"))
letters_sqrtIP <- c("log2_support", paste0("log2_support_X_", "sqrtIP"), "log2_oppose", paste0("log2_oppose_X_", "sqrtIP"))
atypicality_anyIP <- c("atypicality", paste0("atypicality_X_", "anyIP"))
atypicality_numIP <- c("atypicality", paste0("atypicality_X_", "numIP"))
atypicality_sqrtIP <- c("atypicality", paste0("atypicality_X_", "sqrtIP"))

r1 <- glm(
  build_fmla("delayed", c(project_type, physical, letters_anyIP, hearing, atypicality_anyIP, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=df, family=binomial(link="logit")
)
r2 <- glm(
  build_fmla("delayed", c(project_type, physical, letters_numIP, hearing, atypicality_numIP, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=df, family=binomial(link="logit")
)
r3 <- glm(
  build_fmla("delayed", c(project_type, physical, letters_sqrtIP, hearing, atypicality_sqrtIP, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=df, family=binomial(link="logit")
)
r4 <- glm(
  build_fmla("attached", c(project_type, physical, letters_anyIP, hearing, atypicality_anyIP, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)
r5 <- glm(
  build_fmla("attached", c(project_type, physical, letters_numIP, hearing, atypicality_numIP, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)
r6 <- glm(
  build_fmla("attached", c(project_type, physical, letters_sqrtIP, hearing, atypicality_sqrtIP, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)

stargazer(
  r1, r2, r3, r4, r5, r6,
  type="text",
  keep=c(keepvars, letters_anyIP, letters_numIP, letters_sqrtIP, atypicality_anyIP, atypicality_numIP, atypicality_sqrtIP)
)

coefs_df <- rbind(
  extract_reg(r1, "r1", delay_null_LL),
  extract_reg(r2, "r2", delay_null_LL),
  extract_reg(r3, "r3", delay_null_LL),
  extract_reg(r4, "r4", attach_null_LL),
  extract_reg(r5, "r5", attach_null_LL),
  extract_reg(r6, "r6", attach_null_LL)
)

out_filename <- paste0(DATA_PATH, "/intermediate_data/cpc/twostage_X_IP_coefs.parquet")
write_parquet(coefs_df, out_filename)


# ---- Endogenous agenda -------------------------------------------------------

cc_null_LL <- as.numeric(logLik(glm(is_consent_calendar ~ 1, data=df, family=binomial(link="logit"))))
ao_null_LL <- as.numeric(logLik(lm(agenda_order ~ 1, data=df)))

r1 <- glm(
  build_fmla("is_consent_calendar", c(project_type, physical, letters, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=df, family=binomial(link="logit")
)
r2 <- lm(
  build_fmla("agenda_order", c(project_type, physical, letters, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=df
)

stargazer(
  r1, r2, type="text",
  keep=keepvars
)

coefs_df <- rbind(
  extract_reg(r1, "r1", cc_null_LL),
  extract_reg(r2, "r2", ao_null_LL)
)

out_filename <- paste0(DATA_PATH, "/intermediate_data/cpc/endogenous_agenda_coefs.parquet")
write_parquet(coefs_df, out_filename)


# ---- Kick tires on political economy -----------------------------------------

cm_fe <- grep("^cm_", names(df), value=TRUE)[-1]
cdm_fe <- grep("^cdm_", names(df), value=TRUE)[-1]

r1 <- glm(
  build_fmla("delayed", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe, cm_fe)),
  data=df, family=binomial(link="logit")
)
r2 <- glm(
  build_fmla("delayed", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cdm_fe, yr_fe, cluster_fe)),
  data=df, family=binomial(link="logit")
)
r3 <- glm(
  build_fmla("delayed", c(project_type, physical, letters, hearing, atypicality, "council_rep_present", sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=df, family=binomial(link="logit")
)
r4 <- glm(
  build_fmla("attached", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cd_fe, yr_fe, cluster_fe, cm_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)
r5 <- glm(
  build_fmla("attached", c(project_type, physical, letters, hearing, atypicality, sfx_fe, cdm_fe, yr_fe, cluster_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)
r6 <- glm(
  build_fmla("attached", c(project_type, physical, letters, hearing, atypicality, "council_rep_present", sfx_fe, cd_fe, yr_fe, cluster_fe)),
  data=filter(df, delayed==0), family=binomial(link="logit")
)
stargazer(
  r1, r2, r3, r4, r5, r6, type="text",
  keep = c(keepvars, "council_rep_present")
)

coefs_df <- rbind(
  extract_reg(r1, "r1", delay_null_LL),
  extract_reg(r2, "r2", delay_null_LL),
  extract_reg(r3, "r3", delay_null_LL),
  extract_reg(r4, "r4", attach_null_LL),
  extract_reg(r5, "r5", attach_null_LL),
  extract_reg(r6, "r6", attach_null_LL)
)

out_filename <- paste0(DATA_PATH, "/intermediate_data/cpc/twostage_polecon_coefs.parquet")
write_parquet(coefs_df, out_filename)

