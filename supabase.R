# ============================================================
# supabase.R — Persistencia de sesiones via Supabase REST API
# ============================================================
# Requiere: httr2, jsonlite
# Credenciales en .Renviron (local) o variables de entorno (shinyapps.io):
#   SUPABASE_URL=https://xxxx.supabase.co
#   SUPABASE_ANON_KEY=eyJ...
# ============================================================

library(httr2)
library(jsonlite)

# ── Operador de coalescencia nula ─────────────────────────────
`%||%` <- function(x, y) if (is.null(x) || length(x) == 0) y else x

# ── Credenciales (env var con fallback hardcoded) ─────────────
# La anon key es pública por diseño — la seguridad la maneja RLS en Supabase
SB_URL_DEFAULT <- "https://lfxpkookqdmklxcfixln.supabase.co"
SB_KEY_DEFAULT <- "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImxmeHBrb29rcWRta2x4Y2ZpeGxuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzQzNzY2MTksImV4cCI6MjA4OTk1MjYxOX0.q-8SQNY3sVQfKTJaKX4oho0nvKkKcVguDaLBbRXjk_s"

sb_url <- function() {
  v <- Sys.getenv("SUPABASE_URL", unset = "")
  if (nchar(v) > 0) v else SB_URL_DEFAULT
}
sb_key <- function() {
  v <- Sys.getenv("SUPABASE_ANON_KEY", unset = "")
  if (nchar(v) > 0) v else SB_KEY_DEFAULT
}

sb_disponible <- function() {
  u <- sb_url(); k <- sb_key()
  !is.na(u) && nchar(u) > 0 && !is.na(k) && nchar(k) > 0
}

# ── Request base con headers de autenticación ─────────────────
sb_request <- function(path) {
  request(paste0(sb_url(), path)) |>
    req_headers(
      "apikey"        = sb_key(),
      "Authorization" = paste("Bearer", sb_key()),
      "Content-Type"  = "application/json",
      "Prefer"        = "return=representation"
    ) |>
    req_timeout(60)
}

# ── Generar código de 6 caracteres alfanumérico (A-Z, 0-9) ───
generar_codigo <- function() {
  chars <- c(LETTERS, as.character(0:9))
  paste(sample(chars, 6, replace = TRUE), collapse = "")
}

# ── Serializar actividades (sin rutas locales de disco) ───────
# Las imágenes se identifican solo por su basename.
serializar_actividades <- function(actividades) {
  lapply(actividades, function(act) {
    list(
      tipo        = act$tipo,
      tipo_label  = act$tipo_label,
      descripcion = act$descripcion,
      n_imgs      = act$n_imgs,
      img_nombres = as.list(basename(act$imagenes))
    )
  })
}

# ── Subir un archivo binario al Storage ───────────────────────
# storage_path: ruta dentro del bucket, ej. "X7K2MQ/act01_img01.jpg"
sb_subir_imagen <- function(ruta_local, storage_path) {
  ext  <- tolower(tools::file_ext(ruta_local))
  mime <- if (ext == "png") "image/png" else "image/jpeg"

  resp <- request(paste0(sb_url(),
                         "/storage/v1/object/sesiones/", storage_path)) |>
    req_headers(
      "apikey"        = sb_key(),
      "Authorization" = paste("Bearer", sb_key()),
      "Content-Type"  = mime
    ) |>
    req_method("POST") |>
    req_body_file(ruta_local) |>
    req_timeout(60) |>
    req_error(is_error = \(r) FALSE) |>
    req_perform()

  if (resp_status(resp) %/% 100 == 2) {
    list(ok = TRUE)
  } else {
    list(ok = FALSE,
         error = paste0(basename(storage_path), ": HTTP ", resp_status(resp)))
  }
}

# ── Descargar un archivo binario del Storage ─────────────────
sb_descargar_imagen <- function(storage_path, dst_local) {
  resp <- request(paste0(sb_url(),
                         "/storage/v1/object/sesiones/", storage_path)) |>
    req_headers(
      "apikey"        = sb_key(),
      "Authorization" = paste("Bearer", sb_key())
    ) |>
    req_method("GET") |>
    req_timeout(60) |>
    req_error(is_error = \(r) FALSE) |>
    req_perform()

  if (resp_status(resp) == 200) {
    writeBin(resp_body_raw(resp), dst_local)
    list(ok = TRUE)
  } else {
    list(ok = FALSE,
         error = paste0(basename(storage_path), ": HTTP ", resp_status(resp)))
  }
}

# ── GUARDAR SESIÓN ────────────────────────────────────────────
# Retorna list(ok=TRUE, codigo="X7K2MQ", errores_img=character(0))
#      o   list(ok=FALSE, error="mensaje")
sb_guardar_sesion <- function(meta_inputs, actividades, firma_path, img_tmp_dir) {

  if (!sb_disponible()) {
    return(list(ok = FALSE, error = "Supabase no configurado"))
  }

  # Generar código único (hasta 5 intentos ante colisión)
  codigo <- generar_codigo()
  for (i in seq_len(5)) {
    chk <- sb_request("/rest/v1/sesiones") |>
      req_url_query(codigo = paste0("eq.", codigo), select = "codigo") |>
      req_method("GET") |>
      req_error(is_error = \(r) FALSE) |>
      req_perform()
    if (resp_status(chk) == 200 && length(resp_body_json(chk)) == 0) break
    codigo <- generar_codigo()
  }

  # JSON que se guarda en PostgreSQL
  datos <- list(
    meta = list(
      nombre        = meta_inputs$nombre,
      convenio      = meta_inputs$convenio,
      supervisor    = meta_inputs$supervisor,
      mes           = meta_inputs$mes,
      anio          = meta_inputs$anio,
      fecha_emision = as.character(meta_inputs$fecha_emision),
      receso        = meta_inputs$receso,
      tiene_firma   = !is.null(firma_path) && file.exists(firma_path)
    ),
    actividades = serializar_actividades(actividades)
  )

  # 1. Insertar registro en PostgreSQL
  resp_db <- sb_request("/rest/v1/sesiones") |>
    req_method("POST") |>
    req_body_json(list(
      codigo        = codigo,
      datos_json    = datos,
      n_actividades = length(actividades),
      n_imagenes    = sum(sapply(actividades, `[[`, "n_imgs"))
    )) |>
    req_error(is_error = \(r) FALSE) |>
    req_perform()

  if (resp_status(resp_db) %/% 100 != 2) {
    return(list(ok    = FALSE,
                error = paste("Error al guardar datos:", resp_status(resp_db))))
  }

  # 2. Subir imágenes al Storage
  errores_img <- character(0)

  # Firma (si existe)
  if (!is.null(firma_path) && file.exists(firma_path)) {
    ext_f <- tolower(tools::file_ext(firma_path))
    res   <- sb_subir_imagen(firma_path, paste0(codigo, "/firma.", ext_f))
    if (!res$ok) errores_img <- c(errores_img, res$error)
  }

  # Imágenes de actividades
  for (act in actividades) {
    for (img_local in act$imagenes) {
      if (!file.exists(img_local)) next
      res <- sb_subir_imagen(img_local,
                             paste0(codigo, "/", basename(img_local)))
      if (!res$ok) errores_img <- c(errores_img, res$error)
    }
  }

  list(ok = TRUE, codigo = codigo, errores_img = errores_img)
}

# ── CARGAR SESIÓN ─────────────────────────────────────────────
# Retorna list(ok=TRUE, meta=..., actividades=..., firma_path=...)
#      o   list(ok=FALSE, error="mensaje")
sb_cargar_sesion <- function(codigo, img_tmp_dir) {

  if (!sb_disponible()) {
    return(list(ok = FALSE, error = "Supabase no configurado"))
  }

  codigo <- toupper(trimws(codigo))
  if (nchar(codigo) != 6) {
    return(list(ok    = FALSE,
                error = "El código debe tener exactamente 6 caracteres"))
  }

  # 1. Buscar en PostgreSQL
  resp <- sb_request("/rest/v1/sesiones") |>
    req_url_query(codigo = paste0("eq.", codigo), select = "*") |>
    req_method("GET") |>
    req_error(is_error = \(r) FALSE) |>
    req_perform()

  if (resp_status(resp) != 200) {
    return(list(ok    = FALSE,
                error = paste("Error al conectar:", resp_status(resp))))
  }

  rows <- resp_body_json(resp, simplifyVector = FALSE)
  if (length(rows) == 0) {
    return(list(ok    = FALSE,
                error = paste0("No se encontró la sesión '", codigo, "'")))
  }

  datos      <- rows[[1]]$datos_json
  meta       <- datos$meta
  actos_json <- datos$actividades %||% list()

  # 2. Descargar imágenes a carpeta temporal de la sesión
  carpeta <- file.path(img_tmp_dir, paste0("sesion_", codigo))
  dir.create(carpeta, showWarnings = FALSE, recursive = TRUE)

  # Firma
  firma_path_local <- NULL
  if (isTRUE(meta$tiene_firma)) {
    for (ext_f in c("png", "jpg", "jpeg")) {
      dst <- file.path(carpeta, paste0("firma.", ext_f))
      res <- sb_descargar_imagen(paste0(codigo, "/firma.", ext_f), dst)
      if (res$ok) { firma_path_local <- dst; break }
    }
  }

  # Imágenes de actividades
  actividades <- lapply(seq_along(actos_json), function(i) {
    act_json <- actos_json[[i]]
    imgs_locales <- character(0)

    for (nombre_img in (act_json$img_nombres %||% list())) {
      dst <- file.path(carpeta, nombre_img)
      res <- sb_descargar_imagen(paste0(codigo, "/", nombre_img), dst)
      if (res$ok) imgs_locales <- c(imgs_locales, dst)
    }

    list(
      tipo        = act_json$tipo        %||% "otro",
      tipo_label  = act_json$tipo_label  %||% "Otro",
      descripcion = act_json$descripcion %||% "",
      imagenes    = imgs_locales,
      n_imgs      = length(imgs_locales)
    )
  })

  list(
    ok          = TRUE,
    meta        = meta,
    actividades = actividades,
    firma_path  = firma_path_local
  )
}
