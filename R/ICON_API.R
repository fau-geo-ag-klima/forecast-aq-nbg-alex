# ============================================================
# DWD ICON-D2 Nürnberg (über Open-Meteo)
# Daten: stündlich, letzte 48 Stunden (2 Tage) + Vorhersage
# Es werden keine Zeilen gelöscht, neue Werte ersetzen alte
# ============================================================

# Pakete installieren (nur falls noch nicht vorhanden)
pakete <- c("httr2", "dplyr", "lubridate", "readr", "tibble", "jsonlite")
neu <- pakete[!pakete %in% installed.packages()[, "Package"]]
if (length(neu) > 0) install.packages(neu, repos = "https://cloud.r-project.org")

library(httr2)
library(dplyr)
library(lubridate)
library(readr)
library(tibble)
library(jsonlite)

# ------------------------------------------------------------
# 1. Einstellungen
# ------------------------------------------------------------

latitude  <- 49.454
longitude <- 11.078

output_dir  <- "/home/ubuntu/Data_R/R_test_data"
output_file <- file.path(output_dir, "ICON_D2_Nuernberg_Forecast.csv")

variables <- c(
  "temperature_2m",
  "relative_humidity_2m",
  "dew_point_2m",
  "precipitation",
  "surface_pressure"
)

# interner Name = Spaltenname in der CSV
spaltennamen <- c(
  datetime             = "Datum_Zeit_UTC",
  temperature_2m       = "Temperatur_2m_GradC",
  relative_humidity_2m = "Rel_Luftfeuchte_2m_Prozent",
  dew_point_2m         = "Taupunkt_2m_GradC",
  precipitation        = "Niederschlag_Vorstunde_mm",
  surface_pressure     = "Luftdruck_Boden_hPa",
  abgerufen_am         = "Abgerufen_am_UTC"
)

# ------------------------------------------------------------
# 2. Daten herunterladen
# ------------------------------------------------------------

message(format(Sys.time()), " Lade aktuelle ICON-D2-Daten ...")

response <- request("https://api.open-meteo.com/v1/forecast") |>
  req_url_query(
    latitude      = latitude,
    longitude     = longitude,
    hourly        = paste(variables, collapse = ","),
    models        = "icon_d2",
    past_days     = 2,
    forecast_days = 3,
    timezone      = "Europe/Berlin",
    timeformat    = "unixtime"
  ) |>
  req_timeout(180) |>
  req_retry(max_tries = 3) |>
  req_perform()

result <- resp_body_json(response, simplifyVector = TRUE)

if (is.null(result$hourly)) {
  stop("Keine stündlichen Daten erhalten.")
}

# ------------------------------------------------------------
# 3. Daten aufbereiten
# ------------------------------------------------------------

df_neu <- as_tibble(result$hourly) |>
  mutate(datetime = as_datetime(time, tz = "Europe/Berlin")) |>
  select(-time) |>
  relocate(datetime) |>
  mutate(across(all_of(variables), as.numeric)) |>
  filter(!if_all(all_of(variables), is.na)) |>   # leere Stunden entfernen
  mutate(abgerufen_am = Sys.time()) |>
  arrange(datetime)

if (nrow(df_neu) == 0) {
  stop("Die Antwort enthält keine Werte.")
}

# ------------------------------------------------------------
# 4. Kontrolle
# ------------------------------------------------------------

cat("\nStunden:", nrow(df_neu), "\n")
cat("Von:", format(min(df_neu$datetime), "%d.%m.%Y %H:%M"), "\n")
cat("Bis:", format(max(df_neu$datetime), "%d.%m.%Y %H:%M"), "\n")

cat("\nFehlende Werte je Variable:\n")
print(colSums(is.na(df_neu[variables])))

# ------------------------------------------------------------
# 5. Zusammenführen, speichern und anzeigen
# ------------------------------------------------------------

dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

df_gesamt <- df_neu

if (file.exists(output_file)) {
  alt <- read_csv(output_file, show_col_types = FALSE) |>
    rename(any_of(spaltennamen))

  df_gesamt <- bind_rows(df_neu, alt) |>        # neue Werte zuerst
    distinct(datetime, .keep_all = TRUE) |>     # je Stunde nur eine Zeile
    arrange(datetime)

  # Sicherheitsprüfung: es darf keine gespeicherte Stunde fehlen
  stopifnot(all(as.numeric(alt$datetime) %in% as.numeric(df_gesamt$datetime)))

  # Sicherungskopie der bisherigen Datei
  file.copy(output_file, paste0(output_file, ".bak"), overwrite = TRUE)
}

csv_namen <- setNames(names(spaltennamen), spaltennamen)

# erst temporär schreiben, dann ersetzen
tmp_file <- paste0(output_file, ".tmp")
write_csv(rename(df_gesamt, any_of(csv_namen)), tmp_file)
if (!file.rename(tmp_file, output_file)) stop("Speichern fehlgeschlagen.")

message("Gespeichert: ", output_file, " (", nrow(df_gesamt), " Zeilen)")

print(head(df_neu))
print(tail(df_neu))

## TODO: make sure everything runs smoothly!