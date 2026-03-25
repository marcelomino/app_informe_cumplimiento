# ============================================================
# Informe de Cumplimiento Mensual — UER UMAG
# Unidad de Estudios Regionales · Universidad de Magallanes
# ============================================================
# Instalación de dependencias (ejecutar una sola vez):
#   install.packages(c("shiny","bslib","officer","flextable",
#                      "stringr","glue","purrr","lubridate","png","jpeg",
#                      "httr2","jsonlite","rsconnect"))
# ============================================================


library(shiny)
library(bslib)
library(officer)
library(stringr)
library(glue)
library(purrr)
library(lubridate)
library(flextable)
library(png)
library(jpeg)
library(httr2)
library(jsonlite)

logo_path <- "Logo UMAG COLOR.png"
source("supabase.R")

# ── Escalar imagen preservando aspect ratio ──────────────────
escalar_imagen <- function(img_path, max_w = 6.0, max_h = 4.5) {
  ext  <- tolower(tools::file_ext(img_path))
  dims <- tryCatch({
    d <- if (ext == "png") dim(png::readPNG(img_path)) else dim(jpeg::readJPEG(img_path))
    list(h = d[1], w = d[2])
  }, error = function(e) NULL)
  if (is.null(dims)) return(list(w = max_w, h = max_h))
  ratio <- dims$w / dims$h
  if (ratio >= max_w / max_h) list(w = max_w,              h = round(max_w / ratio,   3))
  else                         list(w = round(max_h * ratio, 3), h = max_h)
}

# ── Constantes ───────────────────────────────────────────────
TIPOS <- c(
  "Trabajo de gabinete (análisis / redacción / datos)"  = "trabajo_gabinete",
  "Reunión interna — equipo UER"                        = "reunion_interna",
  "Reunión externa — contraparte u organismo"           = "reunion_externa",
  "Evento académico (congreso / seminario / ponencia)"  = "evento_academico",
  "Taller (organizado o asistido)"                      = "taller",
  "Entrevistas de investigación"                        = "entrevista",
  "Elaboración / Entrega de informe"                    = "informe",  
  "Otros"                                               = "otro"
)

TIPO_BADGE <- c(
  trabajo_gabinete = "secondary",
  reunion_interna  = "info",
  reunion_externa  = "primary",
  evento_academico = "warning",
  taller           = "danger",
  entrevista       = "light",
  informe          = "dark"
)

TIPO_ICONO <- c(
  trabajo_gabinete = "laptop",
  reunion_interna  = "people-group",
  reunion_externa  = "handshake",
  evento_academico = "graduation-cap",
  taller           = "chalkboard-user",
  entrevista       = "comments",
  informe          = "file-lines",
  otro             = "ellipsis"
)

# Paleta muted por tipo (hex): dos tonos por familia temática
TIPO_COLOR <- c(
  reunion_interna  = "#6741d9",   # violeta
  reunion_externa  = "#9c36b5",   # morado
  trabajo_gabinete = "#1971c2",   # azul
  informe          = "#3b5bdb",   # azul índigo
  evento_academico = "#e67700",   # naranja
  taller           = "#c97d10",   # ámbar oscuro
  entrevista       = "#2f9e44",   # verde
  otro             = "#868e96"    # gris
)

MESES <- setNames(1:12, c(
  "01 — Enero","02 — Febrero","03 — Marzo","04 — Abril",
  "05 — Mayo","06 — Junio","07 — Julio","08 — Agosto",
  "09 — Septiembre","10 — Octubre","11 — Noviembre","12 — Diciembre"
))
MESES_ES <- c("enero","febrero","marzo","abril","mayo","junio",
              "julio","agosto","septiembre","octubre","noviembre","diciembre")
MESES_TITULO <- c("Enero","Febrero","Marzo","Abril","Mayo","Junio",
                  "Julio","Agosto","Septiembre","Octubre","Noviembre","Diciembre")

# ── Fecha larga en español (sin depender del locale del SO) ──
fecha_larga_es <- function(fecha) {
  d <- as.Date(fecha)
  paste0(format(d, "%d"), " de ", MESES_ES[as.integer(format(d, "%m"))], " de ", format(d, "%Y"))
}

# ============================================================
# GENERACIÓN DEL DOCUMENTO .docx (officer)
# ============================================================
generar_docx <- function(meta, actividades, firma_path = NULL) {

  logo_abs <- normalizePath(logo_path, mustWork = FALSE)

  # ── Propiedades de texto ──────────────────────────────────
  # Header: Berlin Sans FB (fuente del documento modelo)
  fp_hd   <- fp_text(font.family = "Berlin Sans FB", font.size = 10, color = "#333333")
  fp_hd_s <- fp_text(font.family = "Berlin Sans FB", font.size = 8,  color = "#555555")
  # Cuerpo: Arial (fuente del documento modelo)
  fp_tit  <- fp_text(font.family = "Arial", font.size = 11, bold = TRUE)
  fp_sub  <- fp_text(font.family = "Arial", font.size = 8,  color = "#555555")
  fp_bod  <- fp_text(font.family = "Arial", font.size = 9)
  fp_bld  <- fp_text(font.family = "Arial", font.size = 10, bold = TRUE)
  fp_blds <- fp_text(font.family = "Arial", font.size = 9,  bold = TRUE)
  fp_und  <- fp_text(font.family = "Arial", font.size = 9,  underline = TRUE)
  fp_act  <- fp_text(font.family = "Arial", font.size = 10)
  fp_ann  <- fp_text(font.family = "Arial", font.size = 9,  italic = TRUE, color = "#999999")

  # ── Propiedades de párrafo ────────────────────────────────
  pp_lft  <- fp_par(text.align = "left",    line_spacing = 1,    padding.top = 0, padding.bottom = 0)
  pp_rgt  <- fp_par(text.align = "right",   line_spacing = 1,    padding.top = 0, padding.bottom = 0)
  pp_ctr  <- fp_par(text.align = "center",  line_spacing = 1,    padding.top = 2, padding.bottom = 2)
  pp_jst  <- fp_par(text.align = "justify", line_spacing = 1.15, padding.top = 1, padding.bottom = 1)
  # Separador azul (una sola línea bajo la dirección física)
  pp_sep  <- fp_par(text.align = "center",  line_spacing = 1,
                    border.bottom = fp_border(color = "#002060", width = 1.5),
                    padding.top = 0, padding.bottom = 4)

  # ── Documento en blanco (tamaño carta) ───────────────────
  doc <- read_docx() |>
    body_set_default_section(prop_section(
      page_size    = page_size(width = 8.5, height = 11),
      page_margins = page_mar(top = 1, bottom = 1, left = 1.2, right = 1.2,
                              header = 0.5, footer = 0.5)
    ))

  # ── ENCABEZADO (tabla 2 columnas: logo | institución) ────
  # Ancho total del contenido: 8.5 - 1.2 - 1.2 = 6.1 pulgadas
  hdr_data <- data.frame(
    col_logo = c("", ""),
    col_info = c(
      "Direcci\u00f3n de Gesti\u00f3n y Desarrollo de Personas",
      "Unidad de Gesti\u00f3n de Personas - Honorarios"
    ),
    stringsAsFactors = FALSE
  )

  fp_hd_ft <- fp_text(font.family = "Berlin Sans FB", font.size = 10, color = "#333333")

  ft_hdr <- flextable(hdr_data) |>
    delete_part(part = "header") |>
    merge_v(j = 1) |>
    compose(i = 1, j = 2, value = as_paragraph(
      as_chunk("Direcci\u00f3n de Gesti\u00f3n y Desarrollo de Personas", props = fp_hd_ft)
    )) |>
    compose(i = 2, j = 2, value = as_paragraph(
      as_chunk("Unidad de Gesti\u00f3n de Personas - Honorarios", props = fp_hd_ft)
    )) |>
    align(j = 1, align = "left",  part = "body") |>
    align(j = 2, align = "right", part = "body") |>
    valign(j = 1,      valign = "center", part = "body") |>
    valign(i = 1, j = 2, valign = "bottom", part = "body") |>
    valign(i = 2, j = 2, valign = "top",    part = "body") |>
    border_remove() |>
    width(j = 1, width = 2.50) |>
    width(j = 2, width = 3.60) |>
    height(i = 1:2, height = 0.325) |>
    hrule(i = 1:2, rule = "atleast") |>
    padding(padding = 0, part = "body") |>
    padding(i = 1, j = 2, padding.top = 4, padding.bottom = 1,
            padding.left = 0, padding.right = 4, part = "body") |>
    padding(i = 2, j = 2, padding.top = 1, padding.bottom = 4,
            padding.left = 0, padding.right = 4, part = "body") |>
    set_table_properties(layout = "fixed")

  if (file.exists(logo_abs)) {
    ft_hdr <- ft_hdr |>
      compose(i = 1, j = 1, value = as_paragraph(
        as_image(src = logo_abs, width = 1.69, height = 0.65)
      ))
  }

  doc <- doc |>
    body_add_flextable(ft_hdr) |>
    # Dirección física (centro) + línea separadora azul
    body_add_fpar(fpar(
      ftext("Avda. Bulnes 01855 \u2013 Punta Arenas, regi\u00f3n de Magallanes y de la Ant\u00e1rtica Chilena \u2013 www.umag.cl",
            fp_hd_s),
      fp_p = pp_sep
    )) |>
    body_add_par("", style = "Normal")

  # ── TÍTULOS ───────────────────────────────────────────────
  doc <- doc |>
    body_add_fpar(fpar(ftext("INFORME MENSUAL CUMPLIMIENTO DE SERVICIOS",    fp_tit), fp_p = pp_ctr)) |>
    body_add_fpar(fpar(ftext("PERSONAL NO DOCENTE CONTRATADO A HONORARIOS",  fp_tit), fp_p = pp_ctr)) |>
    body_add_fpar(fpar(ftext("(resguardar el informe de cumplimiento y sus respaldos)", fp_sub), fp_p = pp_ctr)) |>
    body_add_par("", style = "Normal")

  # ── CAMPOS DE METADATOS ───────────────────────────────────
  # Formato del modelo: LABEL [tab] : valor  (Arial 9pt, justificado)
  campos <- list(
    c("NOMBRE PRESTADOR DE SERVICIOS", meta$nombre),
    c("N\u00b0 CONVENIO",              meta$convenio),
    c("NOMBRE SUPERVISOR DIRECTO",     meta$supervisor),
    c("PERIODO QUE SE INFORMA",        meta$periodo)
  )
  for (cam in campos) {
    doc <- doc |> body_add_fpar(fpar(
      ftext(cam[1],      fp_bod),
      ftext("\t: ",      fp_bod),
      ftext(cam[2],      fp_bod),
      fp_p = pp_jst
    ))
  }

  # ── ACTIVIDADES ───────────────────────────────────────────
  doc <- doc |>
    body_add_par("", style = "Normal") |>
    body_add_fpar(fpar(ftext("ACTIVIDADES REALIZADAS:", fp_bld), fp_p = pp_lft)) |>
    body_add_fpar(fpar(
      ftext("(adjuntar documentos respaldatorios y evidencias de las labores realizadas)", fp_und),
      fp_p = pp_lft))

  for (i in seq_along(actividades)) {
    act <- actividades[[i]]
    doc <- doc |> body_add_fpar(fpar(
      ftext(paste0(i, ". ", str_trim(act$descripcion)), fp_act),
      fp_p = fp_par(text.align = "justify", line_spacing = 1.15,
                    padding.top = 2, padding.bottom = 0)
    ))
  }

  # Receso (opcional) — Arial bold 9pt, justificado
  if (!is.null(meta$receso) && nchar(str_trim(meta$receso)) > 0) {
    doc <- doc |>
      body_add_par("", style = "Normal") |>
      body_add_fpar(fpar(ftext(str_to_upper(str_trim(meta$receso)), fp_blds), fp_p = pp_jst))
  }

  # ── DECLARACIÓN Y FIRMAS ──────────────────────────────────
  doc <- doc |>
    body_add_par("", style = "Normal") |>
    body_add_fpar(fpar(
      ftext(paste0(
        "Se declara que se ha cumplido con los objetivos estipulados en el convenio indicado, ",
        "y se deja constancia de que no existe ni subordinaci\u00f3n ni dependencia en las tareas realizadas."
      ), fp_bod), fp_p = pp_jst)) |>
    body_add_par("", style = "Normal")

  # Imagen de firma (5.2 x 2.8 cm) sobre "FIRMA PRESTADOR DE SERVICIO"
  firma_w_in <- 5.2 / 2.54
  firma_h_in <- 2.8 / 2.54

  if (!is.null(firma_path) && file.exists(firma_path)) {
    ft_firma <- flextable(data.frame(col1 = "", col2 = "")) |>
      delete_part(part = "header") |>
      border_remove() |>
      compose(i = 1, j = 1, value = as_paragraph(
        as_image(src = firma_path, width = firma_w_in, height = firma_h_in)
      )) |>
      align(j = 1:2, align = "center", part = "body") |>
      width(j = 1, width = 3.05) |>
      width(j = 2, width = 3.05) |>
      padding(padding = 0, part = "body") |>
      set_table_properties(layout = "fixed")
    doc <- doc |> body_add_flextable(ft_firma)
  } else {
    doc <- doc |>
      body_add_par("", style = "Normal") |>
      body_add_par("", style = "Normal") |>
      body_add_par("", style = "Normal")
  }

  doc <- doc |>
    body_add_fpar(fpar(
      ftext("FIRMA PRESTADOR DE SERVICIO", fp_blds),
      ftext(strrep("\u00a0", 28),          fp_bod),
      ftext("FIRMA SUPERVISOR DIRECTO",    fp_blds),
      fp_p = pp_ctr)) |>
    body_add_par("", style = "Normal") |>
    body_add_fpar(fpar(
      ftext(paste0("Punta Arenas, ", meta$fecha_larga), fp_bod),
      fp_p = pp_ctr))

  # ── ANEXOS (página nueva) ─────────────────────────────────
  doc <- doc |>
    body_add_fpar(fpar(run_pagebreak())) |>
    body_add_fpar(fpar(ftext("ANEXOS", fp_bld), fp_p = pp_lft)) |>
    body_add_fpar(fpar(
      ftext(paste0(
        "Medios de verificaci\u00f3n (productos intermedios, finales, ",
        "participaci\u00f3n en reuniones y/o seminarios)"
      ), fp_bld), fp_p = pp_lft))

  for (i in seq_along(actividades)) {
    act <- actividades[[i]]
    doc <- doc |>
      body_add_par("", style = "Normal") |>
      body_add_fpar(fpar(
        ftext(paste0(i, ". ", str_trim(act$descripcion)), fp_bld),
        fp_p = pp_lft))

    if (length(act$imagenes) > 0) {
      for (img_path in act$imagenes) {
        if (!file.exists(img_path)) next
        ext <- tolower(tools::file_ext(img_path))
        if (!ext %in% c("png", "jpg", "jpeg")) next
        tryCatch({
          dims <- escalar_imagen(img_path)
          doc <- doc |>
            body_add_img(src = img_path, width = dims$w, height = dims$h) |>
            body_add_par("", style = "Normal")
        }, error = function(e) {
          doc <<- doc |> body_add_fpar(fpar(
            ftext(paste0("[Error al insertar: ", basename(img_path), "]"), fp_ann),
            fp_p = pp_ctr))
        })
      }
    } else {
      doc <- doc |> body_add_fpar(fpar(
        ftext("[Sin evidencias adjuntas para esta actividad]", fp_ann),
        fp_p = pp_ctr))
    }
  }

  doc
}

# ============================================================
# UI
# ============================================================
ui <- page_sidebar(
  title = div(
    style = "display: flex; align-items: center; justify-content: space-between; width: 100%;",
    div(
      span("Informe de Cumplimiento Honorarios", style = "font-weight: 600;"),
      span(" \u2014 UER UMAG", style = "font-weight: 300; opacity: 0.8;")
    ),
    actionButton(
      "btn_calendario",
      div(shiny::icon("calendar-days"), " Calendario de pagos 2026"),
      class = "btn btn-outline-light btn-sm",
      style = "font-size: 0.78rem; white-space: nowrap;"
    )
  ),
  theme = bs_theme(
    preset     = "cosmo",
    primary    = "#002060",
    success    = "#1a6b3c",
    "navbar-bg" = "#002060",
    base_font  = font_google("Inter")
  ),
  fillable = FALSE,

  # ── SIDEBAR ──────────────────────────────────────────────
  sidebar = sidebar(
    width = 290, open = "open",
    bg = "#f5f7fa",

    # ── Guía de uso ───────────────────────────────────────────
    div(class = "d-grid mb-2",
        actionButton("btn_guia",
                     div(shiny::icon("circle-question"), " Gu\u00eda de uso de la aplicaci\u00f3n"),
                     class = "btn-outline-secondary btn-sm w-100")),

    hr(style = "margin: 8px 0 12px 0;"),

    # Profesional
    div(class = "mb-1", tags$label(class = "form-label fw-semibold text-muted small", shiny::icon("user"), " Profesional")),
    textInput("miembro", NULL, placeholder = "Nombre completo del profesional", width = "100%"),
    div(
      style = "display: grid; grid-template-columns: 1fr 1fr; gap: 8px;",
      div(textInput("convenio",  "N° Convenio", width = "100%")),
      div(textInput("supervisor","Supervisor",   width = "100%"))
    ),

    hr(style = "margin: 12px 0;"),

    # Período
    div(class = "mb-1", tags$label(class = "form-label fw-semibold text-muted small", shiny::icon("calendar-days"), " Período del informe")),
    div(
      style = "display: grid; grid-template-columns: 3fr 2fr; gap: 8px;",
      selectInput("mes",  NULL, choices = MESES, selected = month(Sys.Date()), width = "100%"),
      numericInput("anio", NULL, value = year(Sys.Date()), min = 2020, max = 2035, width = "100%")
    ),
    dateInput("fecha_emision", "Fecha de emisión",
              value = Sys.Date(), language = "es", format = "dd/mm/yyyy", width = "100%"),
    textInput("receso", "Receso universitario",
              placeholder = "Ej: Receso 17 al 28 de febrero", width = "100%"),

    hr(style = "margin: 12px 0;"),

    # Firma
    div(class = "mb-1", tags$label(class = "form-label fw-semibold text-muted small", shiny::icon("signature"), " Firma del prestador (opcional)")),
    fileInput("firma_img", NULL,
              accept      = c("image/png", "image/jpeg", "image/jpg"),
              placeholder = "Sin imagen de firma",
              buttonLabel = div(shiny::icon("signature"), " Subir firma"),
              width = "100%"),

    hr(style = "margin: 12px 0;"),

    # Sesión en la nube (solo visible si Supabase está configurado)
    if (sb_disponible()) tagList(
      div(
        class = "card border-primary border-opacity-25 rounded p-2 mb-2",
        style = "background:#f0f4ff;",

        # Título sección
        div(class = "fw-semibold text-primary mb-1 small",
            shiny::icon("cloud"), " Guardar y retomar tu trabajo"),

        # Guardar
        tags$p(class = "text-muted mb-1",
               style = "font-size:0.78rem; line-height:1.3;",
               "Haz clic para guardar tu avance. Recibirás un ",
               tags$strong("código de 6 letras"), " para retomarlo después."),
        div(class = "d-grid mb-2",
            actionButton("btn_guardar_sesion",
                         div(shiny::icon("floppy-disk"), " Guardar mi progreso"),
                         class = "btn-primary btn-sm w-100")),

        # Retomar
        tags$p(class = "text-muted mb-1",
               style = "font-size:0.78rem; line-height:1.3;",
               shiny::icon("rotate-right"), " ¿Ya tienes un código? Ingrésalo para retomar:"),
        div(
          style = "display:flex; gap:4px;",
          div(style = "flex:1;",
              textInput("codigo_sesion", NULL,
                        placeholder = "Ej: A3B7K2", width = "100%")),
          div(actionButton("btn_cargar_sesion",
                           div(shiny::icon("cloud-arrow-down"), " Retomar"),
                           class = "btn-outline-primary btn-sm",
                           title = "Cargar sesión guardada"))
        ),

        uiOutput("sesion_estado")
      ),
      hr(style = "margin: 12px 0;")
    ),

    # Estado + botón
    uiOutput("estado_sidebar"),
    br(),
    div(class = "d-grid",
        downloadButton("descargar", label = div(shiny::icon("file-word"), " Generar informe .docx"),
                       class = "btn-primary fw-bold"))
  ),

  # ── RESUMEN POR TIPO ────────────────────────────────────
  uiOutput("resumen_tipos"),

  # ── CONTENIDO PRINCIPAL ───────────────────────────────────
  navset_card_tab(
    id = "tabs",

    # TAB 1 — Registrar actividades
    nav_panel(
      title = tagList(shiny::icon("list-check"), " Actividades"),

      layout_columns(
        col_widths = c(5, 7),
        gap = "1rem",

        # Formulario
        card(
          height = "auto",
          uiOutput("form_card_header"),
          card_body(
            selectInput("tipo_act", "Tipo de actividad", choices = TIPOS, width = "100%"),
            textAreaInput("desc_act", "Descripción de la actividad",
                          rows = 5, width = "100%",
                          placeholder = "Describe la actividad con detalle suficiente para el informe oficial..."),
            uiOutput("file_input_ui"),
            tags$small(class = "text-muted",
              shiny::icon("circle-info"), " Formatos aceptados: PNG, JPG/JPEG. Puedes subir múltiples imágenes."
            ),
            br(), br(),
            uiOutput("form_btn")
          )
        ),

        # Lista de actividades
        card(
          height = "auto",
          card_header(
            class = "d-flex justify-content-between align-items-center",
            div(shiny::icon("bars"), " Actividades del mes"),
            uiOutput("conteo_actividades_header")
          ),
          card_body(
            style = "min-height: 300px;",
            uiOutput("lista_actividades")
          )
        )
      )
    ),

    # TAB 2 — Vista previa
    nav_panel(
      title = tagList(shiny::icon("eye"), " Vista previa"),
      card(
        card_header(shiny::icon("file-lines"), " Resumen del informe"),
        card_body(uiOutput("vista_previa"))
      )
    )
  ),

  # ── FOOTER ───────────────────────────────────────────────
  tags$footer(
    style = paste(
      "margin-top: 3rem;"
    ),

    # Separador elegante con degradado
    tags$div(
      style = paste(
        "height: 1px;",
        "background: linear-gradient(to right, transparent, #ced4da, transparent);",
        "margin-bottom: 0;"
      )
    ),

    # Bloque de metadatos con fondo tenue
    tags$div(
      style = paste(
        "background: #f8f9fa;",
        "border-top: 1px solid #f1f3f5;",
        "padding: 1rem 1.5rem;",
        "font-size: 0.78rem; color: #6c757d;",
        "text-align: center;"
      ),
      div(
        "Desarrollado por Marcelo Mi\u00f1o",
        " \u2014 Unidad de Estudios Regionales (",
        tags$strong("UER-UMAG"), ")",
        tags$span(style = "margin: 0 8px; color:#ced4da;", "|"),
        tags$a(
          href   = "https://github.com/marcelomino/informe-cumplimiento-uer",
          target = "_blank",
          style  = "color:#6c757d; text-decoration:none;",
          shiny::icon("github"), " GitHub"
        ),
        tags$span(style = "margin: 0 8px; color:#ced4da;", "|"),
        tags$a(
          href   = "https://creativecommons.org/licenses/by/4.0/deed.es",
          target = "_blank",
          style  = "color:#6c757d; text-decoration:none;",
          tags$img(
            src   = "https://licensebuttons.net/l/by/4.0/80x15.png",
            alt   = "Licencia Creative Commons BY 4.0",
            style = "vertical-align:middle; margin-right:4px;"
          ),
          "CC BY 4.0"
        )
      ),
      div(
        style = "margin-top: 5px; font-size: 0.73rem; color: #adb5bd;",
        shiny::icon("robot", style = "font-size:0.72rem;"),
        " Con asistencia de IA \u2014 ",
        tags$a(
          href   = "https://www.anthropic.com",
          target = "_blank",
          style  = "color:#adb5bd; text-decoration:none;",
          "Claude (Anthropic)"
        )
      )
    )
  )
)

# ============================================================
# SERVER
# ============================================================
server <- function(input, output, session) {

  img_tmp_dir <- file.path(tempdir(), paste0("uer_informe_", Sys.getpid()))

  # ── CALENDARIO DE PAGOS 2026 ───────────────────────────────
  observeEvent(input$btn_calendario, {
    showModal(modalDialog(
      title = div(shiny::icon("calendar-days", style = "color:#002060;"),
                  " Calendario de Pagos de Convenios a Honorarios \u2014 A\u00f1o 2026"),
      size  = "l",
      easyClose = TRUE,
      footer = modalButton("Cerrar"),

      tags$div(
        tags$p(class = "text-muted small mb-3",
          "Para su conocimiento y gestiones correspondientes, se adjunta el siguiente calendario de pagos."),

        tags$table(
          class = "table table-bordered table-sm table-striped text-center",
          style = "font-size: 0.82rem;",
          tags$thead(
            class = "table-dark",
            tags$tr(
              tags$th("VISAR PAGOS"),
              tags$th(div("EMISIÓN DE BOLETAS", tags$br(), tags$small("www.sii.cl"))),
              tags$th("MES A PAGAR"),
              tags$th("FECHA DE PAGO")
            )
          ),
          tags$tbody(
            tags$tr(
              tags$td("22-23 enero"),
              tags$td(class = "text-start",
                tags$div("Emisi\u00f3n de boletas: 26-27-28 enero."),
                tags$div(tags$small(class = "text-muted", "Fecha de boleta: 02/02/2026"))),
              tags$td(tags$strong("ENERO")),
              tags$td("13 de febrero")
            ),
            tags$tr(
              tags$td("2-3-4 marzo"),
              tags$td("5-6-9 marzo"),
              tags$td(tags$strong("FEBRERO")),
              tags$td("13 de marzo")
            ),
            tags$tr(
              tags$td("27-30-31 marzo"),
              tags$td("1-2-6 abril"),
              tags$td(tags$strong("MARZO")),
              tags$td("15 de abril")
            ),
            tags$tr(
              tags$td("28-29-30 abril"),
              tags$td("4-5-6 mayo"),
              tags$td(tags$strong("ABRIL")),
              tags$td("15 de mayo")
            ),
            tags$tr(
              tags$td("27-28-29 mayo"),
              tags$td("1-2-3 junio"),
              tags$td(tags$strong("MAYO")),
              tags$td("15 de junio")
            ),
            tags$tr(
              tags$td("25-26-30 junio"),
              tags$td("1-2-3 julio"),
              tags$td(tags$strong("JUNIO")),
              tags$td("15 de julio")
            ),
            tags$tr(
              tags$td("29-30-31 julio"),
              tags$td("3-4-5 agosto"),
              tags$td(tags$strong("JULIO")),
              tags$td("14 de agosto")
            ),
            tags$tr(
              tags$td("27-28-31 agosto"),
              tags$td("1-2-3 septiembre"),
              tags$td(tags$strong("AGOSTO")),
              tags$td("15 de septiembre")
            ),
            tags$tr(
              tags$td("28-29-30 septiembre"),
              tags$td("1-2-5 octubre"),
              tags$td(tags$strong("SEPTIEMBRE")),
              tags$td("15 de octubre")
            ),
            tags$tr(
              tags$td("28-29-30 octubre"),
              tags$td("2-3-4 noviembre"),
              tags$td(tags$strong("OCTUBRE")),
              tags$td("13 de noviembre")
            ),
            tags$tr(
              tags$td("26-27-30 noviembre"),
              tags$td("1-2-3 diciembre"),
              tags$td(tags$strong("NOVIEMBRE")),
              tags$td("15 de diciembre")
            ),
            tags$tr(
              tags$td("28-29-30 diciembre"),
              tags$td("4-5-6 enero/2027"),
              tags$td(tags$strong("DICIEMBRE")),
              tags$td("15 de enero/2027")
            )
          )
        ),
        tags$p(class = "text-muted small mb-0",
          shiny::icon("circle-info"),
          " Fechas sujetas a modificaci\u00f3n seg\u00fan calendario Acad\u00e9mico 2026.")
      )
    ))
  })

  # ── GUÍA DE USO ────────────────────────────────────────────
  observeEvent(input$btn_guia, {
    showModal(modalDialog(
      title = div(shiny::icon("circle-question", style = "color:#002060;"),
                  " Gu\u00eda de uso \u2014 Informe de Cumplimiento"),
      size  = "l",
      easyClose = TRUE,
      footer = modalButton("Entendido"),

      # Contenido
      tags$div(
        # Paso 1
        tags$h6(class = "text-primary fw-bold mt-2",
                shiny::icon("1"), " Completa los datos del profesional"),
        tags$p(class = "small",
          "En el panel izquierdo ingresa tu nombre completo, N\u00b0 de convenio y nombre del supervisor. ",
          "Luego selecciona el mes y a\u00f1o del informe y la fecha de emisi\u00f3n."),

        tags$hr(),

        # Paso 2
        tags$h6(class = "text-primary fw-bold",
                shiny::icon("2"), " Registra tus actividades del mes"),
        tags$p(class = "small",
          "En la pesta\u00f1a ", tags$strong("\U0001f5f9 Actividades"), " selecciona el tipo de actividad, ",
          "escribe una descripci\u00f3n detallada y, si tienes, adjunta im\u00e1genes como evidencia ",
          "(puedes subir m\u00e1s de una). Haz clic en ", tags$strong("Agregar actividad"), " para guardarla. ",
          "Repite el proceso para cada actividad del mes."),

        tags$hr(),

        # Paso 2b — Editar actividad
        tags$h6(class = "text-primary fw-bold",
                shiny::icon("pen-to-square"), " Editar una actividad ya ingresada"),
        tags$p(class = "small mb-1",
          "Si necesitas corregir o modificar una actividad ya registrada, haz clic en el bot\u00f3n ",
          tags$strong(shiny::icon("pen-to-square"), " (editar)"),
          " que aparece junto a cada actividad en la lista."),
        tags$ul(class = "small mb-0",
          tags$li("El formulario se precargar\u00e1 con el tipo y descripci\u00f3n de esa actividad."),
          tags$li("Realiza los cambios que necesites y haz clic en ",
                  tags$strong("\U0001f4be Guardar cambios"), "."),
          tags$li("Si subes nuevas im\u00e1genes, reemplazan las anteriores. ",
                  "Si no subes ninguna, las im\u00e1genes originales se conservan."),
          tags$li("Para cancelar sin guardar, haz clic en ",
                  tags$strong("Cancelar edici\u00f3n"), ".")
        ),

        tags$hr(),

        # Paso 3
        tags$h6(class = "text-primary fw-bold",
                shiny::icon("3"), " Firma (opcional)"),
        tags$p(class = "small",
          "Si tienes una imagen de tu firma, s\u00fabela en el campo correspondiente. ",
          "Aparecer\u00e1 autom\u00e1ticamente sobre la l\u00ednea de firma en el documento Word."),

        tags$hr(),

        # Paso 4
        tags$h6(class = "text-primary fw-bold",
                shiny::icon("4"), " Descarga tu informe"),
        tags$p(class = "small",
          "Cuando hayas registrado todas las actividades, haz clic en ",
          tags$strong("\U0001f4c4 Generar informe .docx"),
          " para descargar el documento Word listo para imprimir y firmar."),

        tags$hr(),

        # Guardar sesión
        div(class = "alert alert-primary p-2 mb-0",
            tags$h6(class = "fw-bold mb-1",
                    shiny::icon("cloud"), " \u00bfC\u00f3mo funciona el guardado entre sesiones?"),
            tags$p(class = "small mb-1",
              "Si necesitas cerrar la aplicaci\u00f3n y continuar despu\u00e9s (o desde otro equipo), ",
              "usa el bot\u00f3n ", tags$strong("Guardar mi progreso"),
              " en el panel izquierdo."),
            tags$ul(class = "small mb-1",
              tags$li("Se guardar\u00e1n en la nube tus datos, actividades e im\u00e1genes."),
              tags$li("Recibir\u00e1s un ", tags$strong("c\u00f3digo de 6 letras"),
                      " (ej: ", tags$code("A3B7K2"), "). ",
                      tags$strong("Anota ese c\u00f3digo o toma una captura de pantalla.")),
              tags$li("Para retomar, ingresa el c\u00f3digo en el campo correspondiente y haz clic en ",
                      tags$strong("Retomar"), ".")
            ),
            tags$p(class = "small mb-0 text-muted",
              shiny::icon("circle-info"),
              " Los datos se conservan por 30 d\u00edas.")
        ),

        tags$hr(),

        # Nota final
        div(class = "alert alert-warning p-2 mb-0",
            tags$h6(class = "fw-bold mb-1",
                    shiny::icon("triangle-exclamation"), " Nota importante"),
            tags$p(class = "small mb-1",
              "Esta aplicaci\u00f3n ha sido creada para ayudar a facilitar la (probablemente) latosa tarea  de informar de manera ",
              "ordenada y documentada nuestro trabajo. Sin embargo, pueden haber errores de edici\u00f3n por lo que ",
              "es importante ", tags$strong("revisar el documento final generado por la aplicaci\u00f3n.")),
            tags$p(class = "small mb-1",
              "La entrega del informe es una gesti\u00f3n relevante, independiente de la funcionalidad de esta aplicaci\u00f3n."),
            tags$p(class = "small mb-0",
              "Si tienes comentarios y sugerencias respecto al uso de la aplicaci\u00f3n puedes contactarte a ",
              tags$a(href = "mailto:marcelo.mino@umag.cl", "marcelo.mino@umag.cl"), ".")
        )
      )
    ))
  })
  dir.create(img_tmp_dir, showWarnings = FALSE, recursive = TRUE)

  rv <- reactiveValues(
    actividades  = list(),
    img_counter  = 0,      # para resetear el fileInput al agregar
    img_tmp_dir  = img_tmp_dir,
    firma_path   = NULL,
    ultimo_codigo = NULL,  # último código guardado en Supabase
    edit_idx     = NULL    # índice de la actividad en edición (NULL = modo agregar)
  )

  # ── GUARDAR SESIÓN EN SUPABASE ─────────────────────────────
  observeEvent(input$btn_guardar_sesion, {
    if (length(rv$actividades) == 0) {
      showNotification("Agrega al menos una actividad antes de guardar.",
                       type = "warning", duration = 4)
      return()
    }
    meta_inputs <- list(
      nombre        = input$miembro,
      convenio      = trimws(input$convenio),
      supervisor    = trimws(input$supervisor),
      mes           = as.integer(input$mes),
      anio          = as.integer(input$anio),
      fecha_emision = as.character(input$fecha_emision),
      receso        = trimws(input$receso)
    )
    withProgress(message = "Guardando sesi\u00f3n en la nube...", value = 0.2, {
      res <- sb_guardar_sesion(meta_inputs, rv$actividades,
                               rv$firma_path, rv$img_tmp_dir)
      setProgress(1.0)
    })
    if (res$ok) {
      rv$ultimo_codigo <- res$codigo
      showModal(modalDialog(
        title = div(shiny::icon("circle-check", style = "color:#1a6b3c"),
                    " Sesi\u00f3n guardada"),
        div(class = "text-center py-2",
            p(class = "text-muted mb-1", "Tu c\u00f3digo de sesi\u00f3n es:"),
            div(class = "display-5 fw-bold font-monospace text-primary my-3",
                res$codigo),
            p(class = "text-muted small",
              "Guarda este c\u00f3digo. Te permitir\u00e1 retomar el informe desde cualquier dispositivo."),
            if (length(res$errores_img) > 0)
              div(class = "alert alert-warning small mt-2 text-start",
                  strong("Algunas im\u00e1genes no pudieron subirse:"),
                  tags$ul(lapply(res$errores_img, tags$li)))
        ),
        footer = modalButton("Cerrar"),
        easyClose = TRUE,
        size = "s"
      ))
    } else {
      showNotification(paste("Error al guardar:", res$error),
                       type = "error", duration = 8)
    }
  })

  # ── CARGAR SESIÓN DESDE SUPABASE ───────────────────────────
  observeEvent(input$btn_cargar_sesion, {
    codigo <- trimws(input$codigo_sesion)
    if (nchar(codigo) == 0) {
      showNotification("Ingresa un c\u00f3digo de sesi\u00f3n.", type = "warning")
      return()
    }
    withProgress(message = "Descargando sesi\u00f3n desde la nube...", value = 0.2, {
      res <- sb_cargar_sesion(codigo, rv$img_tmp_dir)
      setProgress(1.0)
    })
    if (!res$ok) {
      showNotification(paste("Error:", res$error), type = "error", duration = 6)
      return()
    }
    m <- res$meta
    updateTextInput(session,    "miembro",       value    = m$nombre       %||% "")
    updateTextInput(session,    "convenio",      value    = m$convenio     %||% "")
    updateTextInput(session,    "supervisor",    value    = m$supervisor   %||% "")
    updateSelectInput(session,  "mes",           selected = as.character(m$mes %||% month(Sys.Date())))
    updateNumericInput(session, "anio",          value    = m$anio         %||% year(Sys.Date()))
    updateDateInput(session,    "fecha_emision", value    = tryCatch(as.Date(m$fecha_emision), error = \(e) Sys.Date()))
    updateTextInput(session,    "receso",        value    = m$receso       %||% "")
    rv$actividades <- res$actividades
    rv$firma_path  <- res$firma_path
    showNotification(
      paste0("Sesi\u00f3n '", toupper(codigo), "' cargada: ",
             length(rv$actividades), " actividad(es)."),
      type = "message", duration = 4
    )
  })

  # ── Estado del bloque de sesión ────────────────────────────
  output$sesion_estado <- renderUI({
    req(rv$ultimo_codigo)
    div(class = "small text-success mt-1",
        shiny::icon("check"), " Guardado: ",
        strong(class = "font-monospace", rv$ultimo_codigo))
  })

  # ── Imagen de firma ────────────────────────────────────────
  observeEvent(input$firma_img, {
    f <- input$firma_img
    if (is.null(f)) return()
    ext <- tolower(tools::file_ext(f$name))
    if (!ext %in% c("png", "jpg", "jpeg")) return()
    dst <- file.path(rv$img_tmp_dir, paste0("firma.", ext))
    file.copy(f$datapath, dst, overwrite = TRUE)
    rv$firma_path <- dst
  })

  # ── FileInput dinámico (se resetea después de agregar) ─────
  output$file_input_ui <- renderUI({
    fileInput(
      paste0("imgs_act_", rv$img_counter),
      label    = "Evidencias (imágenes opcionales)",
      multiple = TRUE,
      accept   = c("image/png", "image/jpeg", "image/jpg"),
      placeholder = "Ningún archivo seleccionado",
      buttonLabel = div(shiny::icon("upload"), " Seleccionar"),
      width = "100%"
    )
  })

  # ── Encabezado dinámico del formulario ────────────────────
  output$form_card_header <- renderUI({
    if (!is.null(rv$edit_idx)) {
      card_header(
        class = "bg-warning-subtle border-bottom fw-semibold text-warning-emphasis",
        shiny::icon("pen-to-square"), " Editando actividad #", rv$edit_idx
      )
    } else {
      card_header(
        class = "bg-light border-bottom fw-semibold text-primary",
        shiny::icon("plus-circle"), " Agregar actividad"
      )
    }
  })

  # ── Botón dinámico del formulario ─────────────────────────
  output$form_btn <- renderUI({
    if (!is.null(rv$edit_idx)) {
      tagList(
        div(class = "d-grid mb-2",
            actionButton("btn_agregar",
                         label = div(shiny::icon("floppy-disk"), " Guardar cambios"),
                         class = "btn-warning fw-bold", width = "100%")),
        div(class = "d-grid",
            actionButton("btn_cancelar_edicion",
                         label = div(shiny::icon("xmark"), " Cancelar edición"),
                         class = "btn-outline-secondary btn-sm", width = "100%"))
      )
    } else {
      div(class = "d-grid",
          actionButton("btn_agregar",
                       label = div(shiny::icon("plus"), " Agregar actividad"),
                       class = "btn-outline-success", width = "100%"))
    }
  })

  # ── Cancelar edición ───────────────────────────────────────
  observeEvent(input$btn_cancelar_edicion, {
    rv$edit_idx <- NULL
    updateSelectInput(session,   "tipo_act",  selected = "trabajo_gabinete")
    updateTextAreaInput(session, "desc_act",  value    = "")
    rv$img_counter <- rv$img_counter + 1
  })

  # ── Agregar / Guardar edición ──────────────────────────────
  observeEvent(input$btn_agregar, {
    desc <- str_trim(input$desc_act)
    if (nchar(desc) < 10) {
      showNotification("\u26a0\ufe0f La descripci\u00f3n es muy corta. Agrega m\u00e1s detalle.",
                       type = "warning", duration = 4)
      return()
    }

    # Capturar imágenes del fileInput actual
    key     <- paste0("imgs_act_", rv$img_counter)
    imgs_up <- input[[key]]

    tipo_label <- names(TIPOS)[TIPOS == input$tipo_act]

    if (!is.null(rv$edit_idx)) {
      # ── MODO EDICIÓN: reemplazar actividad existente ──────
      idx <- rv$edit_idx

      # Mantener imágenes anteriores si no se subieron nuevas
      imagenes_prev <- rv$actividades[[idx]]$imagenes %||% character(0)
      imagenes <- imagenes_prev

      if (!is.null(imgs_up) && nrow(imgs_up) > 0) {
        imagenes <- character(0)
        for (i in seq_len(nrow(imgs_up))) {
          ext <- tolower(tools::file_ext(imgs_up$name[i]))
          dst <- file.path(rv$img_tmp_dir, sprintf("act%02d_img%02d.%s", idx, i, ext))
          ok  <- file.copy(imgs_up$datapath[i], dst, overwrite = TRUE)
          if (ok) imagenes <- c(imagenes, dst)
        }
      }

      rv$actividades[[idx]] <- list(
        tipo        = input$tipo_act,
        tipo_label  = tipo_label,
        descripcion = desc,
        imagenes    = imagenes,
        n_imgs      = length(imagenes)
      )
      rv$edit_idx <- NULL
      showNotification(
        paste0("\u2713 Actividad ", idx, " actualizada"),
        type = "message", duration = 3
      )
    } else {
      # ── MODO AGREGAR: nueva actividad ─────────────────────
      imagenes <- character(0)
      if (!is.null(imgs_up) && nrow(imgs_up) > 0) {
        n_act <- length(rv$actividades) + 1
        for (i in seq_len(nrow(imgs_up))) {
          ext <- tolower(tools::file_ext(imgs_up$name[i]))
          dst <- file.path(rv$img_tmp_dir, sprintf("act%02d_img%02d.%s", n_act, i, ext))
          ok  <- file.copy(imgs_up$datapath[i], dst, overwrite = TRUE)
          if (ok) imagenes <- c(imagenes, dst)
        }
      }

      rv$actividades <- c(rv$actividades, list(list(
        tipo        = input$tipo_act,
        tipo_label  = tipo_label,
        descripcion = desc,
        imagenes    = imagenes,
        n_imgs      = length(imagenes)
      )))

      showNotification(
        paste0("\u2713 Actividad ", length(rv$actividades), " agregada",
               if (length(imagenes) > 0) paste0(" con ", length(imagenes), " imagen(es)") else ""),
        type = "message", duration = 3
      )
    }

    # Reset form
    updateTextAreaInput(session, "desc_act", value = "")
    rv$img_counter <- rv$img_counter + 1

  })

  # ── Eliminar actividades ───────────────────────────────────
  observe({
    lapply(seq_along(rv$actividades), function(i) {
      local({
        idx <- i
        btn <- paste0("del_", idx)
        observeEvent(input[[btn]], {
          rv$actividades[[idx]] <- NULL
          rv$actividades <- compact(rv$actividades)
          if (!is.null(rv$edit_idx) && rv$edit_idx == idx) rv$edit_idx <- NULL
          showNotification("Actividad eliminada.", type = "warning", duration = 2)
        }, ignoreInit = TRUE, once = TRUE)
      })
    })
  })

  # ── Editar actividades ────────────────────────────────────
  observe({
    lapply(seq_along(rv$actividades), function(i) {
      local({
        idx <- i
        btn <- paste0("edit_", idx)
        observeEvent(input[[btn]], {
          act <- rv$actividades[[idx]]
          rv$edit_idx <- idx
          updateSelectInput(session,   "tipo_act",  selected = act$tipo)
          updateTextAreaInput(session, "desc_act",  value    = act$descripcion)
          rv$img_counter <- rv$img_counter + 1   # resetea el fileInput
        }, ignoreInit = TRUE, once = TRUE)
      })
    })
  })

  # ── Lista de actividades ───────────────────────────────────
  output$lista_actividades <- renderUI({
    if (length(rv$actividades) == 0) {
      return(div(
        class = "text-center text-muted py-5",
        shiny::icon("clipboard", style = "font-size:2.5rem; opacity:0.3;"),
        p(class = "mt-3 mb-1", "Sin actividades registradas"),
        tags$small("Usa el formulario para agregar actividades al informe.")
      ))
    }

    tagList(lapply(seq_along(rv$actividades), function(i) {
      act      <- rv$actividades[[i]]
      color_hx <- TIPO_COLOR[act$tipo]
      icono    <- TIPO_ICONO[act$tipo]
      if (is.na(color_hx)) color_hx <- "#868e96"
      if (is.na(icono))    icono    <- "circle"

      div(
        class = "card mb-2 shadow-sm",
        style = paste0("border-left: 4px solid ", color_hx, ";"),
        div(class = "card-body py-2 px-3",
          div(class = "d-flex justify-content-between align-items-start gap-2",
            div(style = "flex: 1; min-width: 0;",
              div(class = "mb-1",
                span(
                  style = paste0(
                    "display:inline-flex; align-items:center; gap:5px;",
                    "padding:2px 9px; border-radius:20px; font-size:0.78rem;",
                    "background:", color_hx, "18;",
                    "color:", color_hx, "; border:1px solid ", color_hx, "44;"
                  ),
                  shiny::icon(icono, style = "font-size:0.8em;"), act$tipo_label
                ),
                if (act$n_imgs > 0)
                  span(class = "badge text-bg-success ms-1",
                       shiny::icon("image"), " ", act$n_imgs)
                else
                  span(class = "badge text-bg-light border text-muted ms-1", "sin imágenes")
              ),
              p(class = "mb-0 small",
                style = "color: #333; word-break: break-word;",
                str_trunc(act$descripcion, 150))
            ),
            div(class = "d-flex align-items-center gap-1 flex-shrink-0",
              span(class = "badge text-bg-light border text-muted",
                   style = "font-size:0.85rem;", paste0("#", i)),
              actionButton(paste0("edit_", i), NULL,
                           icon  = shiny::icon("pen-to-square"),
                           class = "btn btn-sm btn-outline-warning",
                           title = "Editar esta actividad"),
              actionButton(paste0("del_", i), NULL,
                           icon  = shiny::icon("trash"),
                           class = "btn btn-sm btn-outline-danger",
                           title = "Eliminar esta actividad")
            )
          )
        )
      )
    }))
  })

  # ── Resumen por tipo de actividad ──────────────────────────
  output$resumen_tipos <- renderUI({
    acts <- rv$actividades
    if (length(acts) == 0) {
      return(div(
        style = paste(
          "border: 1px dashed #dee2e6; border-radius: 10px;",
          "padding: 10px 16px; margin-bottom: 0.75rem;",
          "text-align: center; color: #adb5bd; font-size: 0.82rem;"
        ),
        shiny::icon("chart-bar"), " Sin actividades registradas"
      ))
    }

    tipos_presentes <- map_chr(acts, "tipo")
    conteos <- sort(table(tipos_presentes), decreasing = TRUE)

    chips <- lapply(names(conteos), function(tipo) {
      n     <- as.integer(conteos[[tipo]])
      color <- TIPO_COLOR[tipo]
      icono <- TIPO_ICONO[tipo]
      label <- names(TIPOS)[TIPOS == tipo]
      if (is.na(color)) color <- "#868e96"
      if (is.na(icono)) icono <- "circle"
      if (length(label) == 0 || is.na(label)) label <- tipo

      div(
        style = paste0(
          "display:inline-flex; align-items:center; gap:6px;",
          "padding:5px 12px; border-radius:20px;",
          "border:1px solid ", color, "44;",
          "background:", color, "12;",
          "color:", color, ";",
          "font-size:0.80rem; white-space:nowrap;"
        ),
        shiny::icon(icono, style = "font-size:0.85em;"),
        span(label),
        tags$strong(style = "margin-left:4px; font-size:0.95rem;", n)
      )
    })

    div(
      style = "display:flex; flex-wrap:wrap; gap:7px; padding:10px 4px; margin-bottom:0.75rem;",
      tagList(chips)
    )
  })

  # ── Header de lista ────────────────────────────────────────
  output$conteo_actividades_header <- renderUI({
    n <- length(rv$actividades)
    if (n == 0) return(NULL)
    span(class = "badge text-bg-primary rounded-pill", n)
  })

  # ── Estado en sidebar ──────────────────────────────────────
  output$estado_sidebar <- renderUI({
    n     <- length(rv$actividades)
    n_img <- sum(map_int(rv$actividades, "n_imgs"))
    if (n == 0) {
      div(class = "alert alert-warning py-2 px-3 mb-0 small",
          shiny::icon("triangle-exclamation"),
          " Sin actividades registradas")
    } else {
      div(class = "alert alert-success py-2 px-3 mb-0 small",
          shiny::icon("circle-check"), " ",
          strong(n), " actividad(es)",
          if (n_img > 0) span(" · ", strong(n_img), " imagen(es)"))
    }
  })

  # ── Vista previa ───────────────────────────────────────────
  output$vista_previa <- renderUI({
    mes_num <- as.integer(input$mes)
    periodo <- paste(MESES_TITULO[mes_num], input$anio)
    fecha   <- tryCatch(fecha_larga_es(input$fecha_emision), error = function(e) "—")

    tagList(
      div(class = "table-responsive",
        tags$table(class = "table table-sm table-bordered mb-4",
          tags$tbody(
            tags$tr(tags$th(class="table-light", style="width:40%","Profesional"),
                    tags$td(input$miembro)),
            tags$tr(tags$th(class="table-light","N° Convenio"),
                    tags$td(input$convenio)),
            tags$tr(tags$th(class="table-light","Supervisor"),
                    tags$td(input$supervisor)),
            tags$tr(tags$th(class="table-light","Período"),
                    tags$td(strong(periodo))),
            tags$tr(tags$th(class="table-light","Fecha de emisión"),
                    tags$td(fecha)),
            if (nchar(str_trim(input$receso)) > 0)
              tags$tr(tags$th(class="table-light","Receso"),
                      tags$td(em(input$receso)))
          )
        )
      ),

      if (length(rv$actividades) > 0) tagList(
        h6(class = "fw-bold", shiny::icon("list-ol"), " Actividades registradas"),
        tags$ol(lapply(rv$actividades, function(act) {
          color_hx <- TIPO_COLOR[act$tipo]
          icono    <- TIPO_ICONO[act$tipo]
          if (is.na(color_hx)) color_hx <- "#868e96"
          if (is.na(icono))    icono    <- "circle"
          tags$li(class = "mb-2",
            span(
              style = paste0(
                "display:inline-flex; align-items:center; gap:5px;",
                "padding:2px 9px; border-radius:20px; font-size:0.78rem;",
                "background:", color_hx, "18;",
                "color:", color_hx, "; border:1px solid ", color_hx, "44;"
              ),
              shiny::icon(icono, style = "font-size:0.8em;"), act$tipo_label
            ),
            if (act$n_imgs > 0) span(class="badge text-bg-success ms-1",
                                     shiny::icon("image"), act$n_imgs),
            br(),
            span(style = "font-size:0.95rem;", act$descripcion)
          )
        }))
      ) else div(class = "alert alert-warning",
                 shiny::icon("triangle-exclamation"),
                 " No hay actividades. Agrega al menos una en la pestaña Actividades.")
    )
  })

  # ── Descarga del .docx ─────────────────────────────────────
  output$descargar <- downloadHandler(
    filename = function() {
      mes_num  <- as.integer(input$mes)
      apellido <- str_split(input$miembro, " ")[[1]] |> rev() |> head(2) |>
        paste(collapse = "_") |> str_to_lower() |>
        str_replace_all("[áéíóú]", c("á"="a","é"="e","í"="i","ó"="o","ú"="u"))
      glue("{input$anio}_{str_pad(mes_num,2,pad='0')}_{MESES_TITULO[mes_num]}_Informe_{apellido}.docx")
    },
    content = function(file) {
      if (length(rv$actividades) == 0) {
        showNotification("Debes agregar al menos una actividad antes de generar el informe.",
                         type = "error", duration = 5)
        return(NULL)
      }

      mes_num <- as.integer(input$mes)
      meta <- list(
        nombre     = input$miembro,
        convenio   = str_trim(input$convenio),
        supervisor = str_trim(input$supervisor),
        periodo    = paste(MESES_TITULO[mes_num], input$anio),
        fecha_larga= fecha_larga_es(input$fecha_emision),
        receso     = str_trim(input$receso)
      )

      withProgress(message = "Generando informe...", detail = "Esto puede tomar unos segundos.", value = 0.3, {
        doc <- generar_docx(meta, rv$actividades, firma_path = rv$firma_path)
        setProgress(0.9, detail = "Guardando archivo...")
        print(doc, target = file)
        setProgress(1.0)
      })
    }
  )
}

shinyApp(ui, server)

