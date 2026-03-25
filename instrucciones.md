# Instrucciones y Documentación del Proyecto
# App Informe de Cumplimiento — UER UMAG

> **Propósito de este documento:** Explicar paso a paso cómo se construyó esta
> aplicación, qué tecnologías se usan y por qué, y qué estudiar para
> profundizar en cada área. Está escrito para alguien que está aprendiendo
> desarrollo web con R.

---

## Índice

1. [¿Qué hace esta aplicación?](#1-qué-hace-esta-aplicación)
2. [Estructura de archivos](#2-estructura-de-archivos)
3. [Tecnologías implementadas](#3-tecnologías-implementadas)
4. [Pasos del proceso de desarrollo](#4-pasos-del-proceso-de-desarrollo)
5. [Supabase en profundidad](#5-supabase-en-profundidad)
6. [Cómo fluyen los datos dentro de la app](#6-cómo-fluyen-los-datos-dentro-de-la-app)
7. [Conceptos clave de R/Shiny usados aquí](#7-conceptos-clave-de-rshiny-usados-aquí)
8. [Variables de entorno y seguridad](#8-variables-de-entorno-y-seguridad)
9. [Deployment (publicar la app)](#9-deployment-publicar-la-app)
10. [Áreas de estudio recomendadas](#10-áreas-de-estudio-recomendadas)

---

## 1. ¿Qué hace esta aplicación?

La **App Informe de Cumplimiento** es una aplicación web desarrollada en R/Shiny
por la Unidad de Estudios Regionales (UER) de la Universidad de Magallanes.

**Problema que resuelve:** Los profesionales contratados a honorarios deben
entregar mensualmente un informe de cumplimiento de servicios en formato Word
(.docx), con un formato específico institucional. Hacerlo manualmente
cada mes es repetitivo, propenso a errores de formato y difícil de estandarizar
entre varios miembros del equipo.

**Solución:** Una interfaz web donde el profesional:
1. Ingresa su nombre, N° de convenio y supervisor (campos de texto libre)
2. Define el período del informe
3. Registra sus actividades del mes con tipo, descripción e imágenes de evidencia
4. Opcionalmente sube una imagen de su firma (se inserta sobre el texto "FIRMA PRESTADOR DE SERVICIO" en el .docx)
5. Hace clic en un botón y descarga el `.docx` terminado, listo para firmar e imprimir

**Funcionalidad extra — Sesiones en la nube:** Mediante Supabase, el usuario
puede guardar su trabajo parcial y retomarlo desde otro dispositivo usando un
código de 6 caracteres.

---

## 2. Estructura de archivos

```
app_informe_cumplimiento/
│
├── app.R                 ← Aplicación principal (UI + Server + generación .docx)
├── supabase.R            ← Módulo de persistencia en la nube (REST API)
│
├── config/
│   └── equipo.yml        ← Datos del equipo (referencia; no se usa en la UI actual)
│
├── Logo UMAG COLOR.png   ← Logo institucional insertado en el encabezado del .docx
├── informe modelo.docx   ← Documento de referencia (formato original)
│
├── .Renviron             ← Credenciales locales (NO se sube a Git/GitHub)
├── .rscignore            ← Archivos excluidos al publicar en shinyapps.io
├── instrucciones.md      ← Este documento
│
└── README.md             ← Instrucciones de instalación y uso
```

> **Estado actual (marzo 2026):** La app está publicada en
> **https://marcelomino.shinyapps.io/informe-cumplimiento-uer**

### El archivo `.Renviron`

```
SUPABASE_URL=https://xxxxxx.supabase.co
SUPABASE_ANON_KEY=eyJhbGci...
```

Este archivo define **variables de entorno**: variables que R lee al iniciar,
pero que no están escritas directamente en el código. Esto es una buena práctica
de seguridad: las credenciales nunca quedan expuestas en el código fuente.

### El archivo `config/equipo.yml`

```yaml
equipo:
  - nombre:     "Claudio Marcelo Miño Ortiz"
    convenio:   "91075"
    supervisor: "Felipe Lagos R."
```

Es un archivo de configuración en formato **YAML**. Al separar los datos de
configuración del código, podemos actualizar el equipo sin tocar `app.R`. El
paquete `yaml` de R lo lee y lo convierte en una lista.

---

## 3. Tecnologías implementadas

### 3.1 R — El lenguaje base

R es un lenguaje estadístico de código abierto, muy popular en ciencias,
investigación y análisis de datos. Aunque no es un lenguaje web en su origen,
el ecosistema de paquetes lo ha convertido en una plataforma completa para
crear aplicaciones de datos.

**¿Por qué R y no Python, JavaScript u otro?**
- El equipo ya usa R para análisis
- El ecosistema R tiene herramientas maduras para generar documentos Word
- Shiny permite crear interfaces web sin saber HTML/CSS/JS

---

### 3.2 Shiny — Framework de aplicaciones web reactivas

**Shiny** (del paquete `shiny`) es el framework que convierte código R en una
aplicación web interactiva. Es desarrollado por Posit (antes RStudio).

#### Arquitectura de Shiny

Una app Shiny tiene dos partes fundamentales:

```
┌─────────────────────────────────────────┐
│                  ui                     │  ← Define qué ve el usuario
│   (layout, inputs, outputs)             │     (HTML generado por R)
└─────────────────────────────────────────┘
                    ↕
┌─────────────────────────────────────────┐
│                server                   │  ← Define qué hace la app
│   (lógica, cálculos, reactividad)       │     (R ejecutándose en el servidor)
└─────────────────────────────────────────┘
```

**Reactividad:** El concepto central de Shiny. En lugar de ejecutar el código
de arriba a abajo (como un script normal), Shiny actualiza automáticamente las
salidas cuando cambian las entradas. Por ejemplo: si el usuario cambia el mes,
la vista previa se actualiza sola sin que el usuario haga clic en "actualizar".

```r
# ENTRADA: el usuario elige un mes
selectInput("mes", "Mes", choices = MESES)

# SALIDA REACTIVA: se actualiza sola cuando cambia "mes"
output$vista_previa <- renderUI({
  paste("Período:", input$mes, input$anio)  # input$mes se lee aquí
})
```

#### `reactiveValues` — Estado mutable de la sesión

```r
rv <- reactiveValues(
  actividades  = list(),   # lista de actividades del mes
  img_counter  = 0,        # contador para resetear el fileInput
  firma_path   = NULL      # ruta local de la imagen de firma
)
```

`reactiveValues` es como una "caja" donde guardamos datos que pueden cambiar
durante la sesión y que, al cambiar, desencadenan actualizaciones en la UI.
Es el equivalente al "estado" en frameworks como React o Vue.

---

### 3.3 bslib — UI con Bootstrap moderno

**bslib** proporciona componentes de interfaz basados en Bootstrap 5 (el
framework CSS más popular del mundo) directamente desde R, sin necesidad de
escribir HTML o CSS manualmente.

Funciones usadas en este proyecto:

| Función | Qué hace |
|---------|----------|
| `page_sidebar()` | Crea el layout con sidebar fijo a la izquierda |
| `sidebar()` | Define el panel lateral |
| `navset_card_tab()` | Crea pestañas con estilo de tarjeta |
| `nav_panel()` | Cada pestaña individual |
| `card()` | Contenedor con sombra y bordes redondeados |
| `card_header()` | Encabezado de la tarjeta |
| `bs_theme()` | Personaliza colores del tema (azul UMAG `#002060`) |
| `layout_columns()` | Divide el espacio en columnas con proporciones |

---

### 3.4 officer — Generación de documentos Word (.docx)

**officer** es el paquete que genera el documento Word. Toma instrucciones en
R y las traduce al formato OOXML que usan los archivos `.docx`.

#### Conceptos fundamentales de officer

**`fp_text()` — Propiedades de texto:**
```r
fp_tit <- fp_text(font.family = "Arial", font.size = 11, bold = TRUE)
fp_sub <- fp_text(font.family = "Arial", font.size = 8, color = "#555555")
```
Define cómo se verá el texto: fuente, tamaño, color, negrita, cursiva, subrayado.

**`fp_par()` — Propiedades de párrafo:**
```r
pp_jst <- fp_par(text.align = "justify", line_spacing = 1.15,
                 padding.top = 1, padding.bottom = 1)
```
Define cómo se distribuye el párrafo: alineación, interlineado, márgenes internos.

**`fpar()` y `ftext()` — Párrafos formateados:**
```r
body_add_fpar(fpar(
  ftext("NOMBRE PRESTADOR", fp_bod),
  ftext("\t: ",             fp_bod),
  ftext(meta$nombre,        fp_bod),
  fp_p = pp_jst
))
```
Permite combinar fragmentos de texto con diferentes formatos dentro de un mismo párrafo.

**`read_docx()` — Crear documento:**
```r
doc <- read_docx() |>
  body_set_default_section(prop_section(
    page_size    = page_size(width = 8.5, height = 11),   # carta
    page_margins = page_mar(top = 1, bottom = 1, ...)
  ))
```
Crea un documento Word vacío con tamaño carta y márgenes definidos.

---

### 3.5 flextable — Tablas dentro del .docx

**flextable** genera tablas altamente personalizadas dentro de documentos Word.
En este proyecto se usa para dos propósitos específicos:

1. **Encabezado del documento:** Una tabla de 2 columnas (logo | nombre institución)
   que imita exactamente el modelo institucional.
2. **Bloque de firmas:** Una tabla de 2 columnas donde a la izquierda va la
   imagen de la firma y a la derecha el espacio para el supervisor.

```r
ft_hdr <- flextable(hdr_data) |>
  delete_part(part = "header") |>   # elimina fila de encabezado de la tabla
  merge_v(j = 1) |>                 # combina celdas verticalmente
  border_remove() |>                # quita todos los bordes
  width(j = 1, width = 2.50) |>    # ancho columna 1 en pulgadas
  width(j = 2, width = 3.60)       # ancho columna 2
```

---

### 3.6 httr2 — Peticiones HTTP (llamadas a la API)

**httr2** es el paquete moderno de R para hacer peticiones HTTP (la comunicación
entre clientes y servidores web). Es la forma en que R "habla" con Supabase.

#### Anatomía de una petición HTTP con httr2

```r
request("https://mi-proyecto.supabase.co/rest/v1/sesiones") |>
  req_headers(
    "apikey"        = "mi_clave",
    "Authorization" = "Bearer mi_clave",
    "Content-Type"  = "application/json"
  ) |>
  req_method("POST") |>
  req_body_json(list(codigo = "ABC123", datos = "...")) |>
  req_timeout(60) |>
  req_error(is_error = \(r) FALSE) |>   # no lanzar error en HTTP 4xx/5xx
  req_perform()                          # ejecutar la petición
```

**Los métodos HTTP** que se usan:
- `GET` — Leer datos (buscar una sesión)
- `POST` — Crear datos (guardar una sesión nueva)

**Headers de autenticación de Supabase:**
- `apikey`: La clave anónima del proyecto
- `Authorization: Bearer <clave>`: Estándar JWT para identificarse

---

### 3.7 jsonlite — Conversión entre R y JSON

**JSON** (JavaScript Object Notation) es el formato estándar para intercambiar
datos en APIs web. `jsonlite` convierte entre listas/data.frames de R y texto JSON.

```r
# R → JSON (para enviar a Supabase)
req_body_json(list(codigo = "ABC123", datos_json = lista_datos))

# JSON → R (para leer desde Supabase)
resp_body_json(resp, simplifyVector = FALSE)
```

---

### 3.8 lubridate — Manejo de fechas

**lubridate** simplifica el trabajo con fechas en R.

```r
month(Sys.Date())   # mes actual como número
year(Sys.Date())    # año actual como número
as.Date(input$fecha_emision)  # convertir texto a fecha
```

---

### 3.9 YAML — Configuración del equipo (referencia)

**YAML** (YAML Ain't Markup Language) es un formato legible por humanos para
datos estructurados, muy usado en configuración. El archivo `config/equipo.yml`
existe como referencia con los datos del equipo, pero **actualmente la app no
lo usa para poblar la UI** — los campos nombre, convenio y supervisor son texto
libre que el usuario completa manualmente en cada sesión.

> Si en el futuro se quisiera volver a un selector con auto-completado,
> `config/equipo.yml` + `purrr::map_chr()` es el punto de partida.

---

## 4. Pasos del proceso de desarrollo

### Fase 1 — Análisis del problema y diseño

**Paso 1: Entender el documento modelo**
- Se analizó el `informe modelo.docx` para entender el formato exacto:
  encabezado institucional, campos de metadatos, listado de actividades,
  sección de firmas y anexos con imágenes.

**Paso 2: Definir los datos necesarios**
- ¿Qué introduce el usuario? → Nombre, convenio, mes/año, actividades, imágenes, firma
- ¿Qué es fijo? → Logo, dirección física, texto institucional, fuentes
- ¿Qué varía por profesional? → Nombre, N° convenio, supervisor (→ `equipo.yml`)

**Paso 3: Diseñar el flujo de usuario**
```
Seleccionar nombre → Elegir período → Agregar actividades → Descargar .docx
```

---

### Fase 2 — Construcción de la generación de documentos

**Paso 4: Recrear el encabezado en officer**
El encabezado tiene logo + texto institucional en dos columnas. La solución fue
usar `flextable` dentro del `.docx`, ya que officer solo maneja tablas simples
y flextable permite composición avanzada (insertar imagen dentro de celda,
combinar celdas, controlar padding por celda individualmente).

**Paso 5: Definir los estilos de texto**
Se identificaron todas las variantes de texto del modelo (fuente, tamaño,
negrita, color) y se crearon los `fp_text()` correspondientes con nombres
descriptivos (`fp_tit`, `fp_sub`, `fp_bod`, etc.) para usarlos de forma
consistente.

**Paso 6: Implementar la función `generar_docx()`**
Se construyó la función que recibe los datos del formulario y produce el
documento. El orden refleja la estructura del informe: encabezado → títulos
→ metadatos → actividades → firmas → salto de página → anexos con imágenes.

**Paso 7: Escalar imágenes correctamente**
Las imágenes adjuntas tienen diferentes proporciones. La función
`escalar_imagen()` lee las dimensiones reales del archivo y calcula el tamaño
máximo que cabe en la página respetando la proporción original
(`aspect ratio`).

---

### Fase 3 — Construcción de la interfaz Shiny

**Paso 8: Diseñar el layout**
Se eligió `page_sidebar()` de bslib por su estructura natural para este tipo
de formulario: controles en el sidebar (datos del profesional, período) y
área principal con pestañas (formulario de actividades | vista previa).

**Paso 9: Gestión dinámica de actividades**
Las actividades son dinámicas: el usuario puede agregar N actividades. La
solución fue almacenarlas en `reactiveValues$actividades` (una lista). Al
hacer clic en "Agregar actividad", se añade un elemento a la lista. La UI
se genera dinámicamente con `renderUI` iterando sobre esa lista.

**Paso 10: Reset del file input**
Shiny no permite limpiar un `fileInput` directamente. La solución implementada
es usar un contador (`img_counter`) para re-renderizar el `fileInput` con un
nuevo `id` cada vez que se agrega una actividad, lo que hace que aparezca vacío.

```r
output$file_input_ui <- renderUI({
  fileInput(paste0("imgs_act_", rv$img_counter), ...)
})
```

**Paso 11: Firma del prestador**
Se implementó un `fileInput` para subir la imagen de la firma. La imagen se
copia a un directorio temporal de la sesión y se pasa a `generar_docx()`.

---

### Fase 4 — Integración con Supabase (persistencia en la nube)

**Paso 12: Crear el proyecto en Supabase**
- Crear cuenta en supabase.com
- Crear nuevo proyecto (elige región → South America)
- El proyecto provee automáticamente:
  - Una base de datos PostgreSQL
  - Una API REST (PostgREST) para esa base de datos
  - Un sistema de Storage para archivos
  - Una URL y una clave anónima (`anon key`)

**Paso 13: Crear la tabla `sesiones` en PostgreSQL**
Desde el SQL Editor de Supabase, se ejecuta:

```sql
CREATE TABLE sesiones (
  id            BIGSERIAL PRIMARY KEY,
  codigo        TEXT UNIQUE NOT NULL,
  datos_json    JSONB,
  n_actividades INTEGER DEFAULT 0,
  n_imagenes    INTEGER DEFAULT 0,
  created_at    TIMESTAMPTZ DEFAULT NOW()
);
```

La columna `datos_json` es de tipo `JSONB` (JSON binario): permite guardar
estructuras complejas (listas anidadas) sin necesidad de crear múltiples tablas.

**Paso 14: Crear el bucket de Storage**
En el panel Storage de Supabase se creó el bucket `sesiones`. Cada sesión
guarda sus archivos en una carpeta con el código como nombre:
```
sesiones/
  ABC123/
    firma.png
    act01_img01.jpg
    act02_img01.jpg
```

**Paso 15: Configurar Row Level Security (RLS)**
Supabase usa RLS para controlar quién puede leer/escribir. Para esta app
(uso interno, clave anónima compartida), se permite acceso total con la
clave anónima:

```sql
-- Habilitar RLS
ALTER TABLE sesiones ENABLE ROW LEVEL SECURITY;

-- Permitir INSERT con clave anónima
CREATE POLICY "anon insert" ON sesiones FOR INSERT TO anon WITH CHECK (true);

-- Permitir SELECT con clave anónima
CREATE POLICY "anon select" ON sesiones FOR SELECT TO anon USING (true);
```

**Paso 16: Escribir el módulo `supabase.R`**
Se creó el archivo con las funciones que encapsulan toda la lógica de Supabase:
- `sb_disponible()` — verifica que las credenciales estén configuradas
- `sb_request()` — construye la petición HTTP base con los headers correctos
- `sb_guardar_sesion()` — serializa los datos, inserta en PostgreSQL y sube imágenes
- `sb_cargar_sesion()` — busca el registro, descarga imágenes, reconstruye el estado

**Paso 17: Integrar el módulo en `app.R`**
Se agregaron dos botones en el sidebar (Guardar / Cargar sesión) que solo
aparecen cuando Supabase está configurado (`if (sb_disponible())`). Esto hace
que la app funcione sin Supabase si las variables de entorno no están definidas.

---

### Fase 5 — Configuración para publicación

**Paso 18: Configurar `.Renviron`**
Las credenciales de Supabase se guardan en `.Renviron` (que R carga
automáticamente al iniciar). En shinyapps.io, se configuran como variables
de entorno en el panel de la app.

**Paso 19: Crear `.rscignore`**
Este archivo le dice a `rsconnect` qué archivos NO subir al publicar
(imágenes temporales, archivos `.env`, etc.).

---

## 5. Supabase en profundidad

### ¿Qué es Supabase?

Supabase es una plataforma **Backend-as-a-Service (BaaS)** de código abierto.
Es el equivalente moderno de Firebase pero usando tecnologías estándar:

| Supabase | Tecnología subyacente |
|----------|----------------------|
| Base de datos | PostgreSQL |
| API automática | PostgREST (REST sobre PostgreSQL) |
| Autenticación | GoTrue |
| Storage | MinIO / S3-compatible |
| Edge Functions | Deno |
| Realtime | Elixir/Phoenix channels |

### ¿Qué se usa en este proyecto?

#### 1. Base de datos PostgreSQL (via REST API)

La tabla `sesiones` almacena un registro por cada sesión guardada. El campo
`datos_json` (tipo JSONB) guarda toda la información del informe como un
objeto JSON anidado:

```json
{
  "meta": {
    "nombre": "Claudio Marcelo Miño Ortiz",
    "convenio": "91075",
    "supervisor": "Felipe Lagos R.",
    "mes": 3,
    "anio": 2026,
    "fecha_emision": "2026-03-24",
    "receso": "",
    "tiene_firma": true
  },
  "actividades": [
    {
      "tipo": "trabajo_gabinete",
      "tipo_label": "Trabajo de gabinete",
      "descripcion": "Análisis de datos estadísticos...",
      "n_imgs": 2,
      "img_nombres": ["act01_img01.jpg", "act01_img02.jpg"]
    }
  ]
}
```

**¿Por qué JSONB en lugar de normalizar en múltiples tablas?**
Para este caso de uso (guardar/restaurar un borrador) es más simple y eficiente
guardar todo como JSON. No necesitamos hacer consultas complejas sobre los datos.

#### 2. PostgREST — La API automática

PostgREST lee la estructura de la base de datos PostgreSQL y genera
automáticamente una API REST. Cada tabla se convierte en un endpoint:

```
GET  /rest/v1/sesiones?codigo=eq.ABC123   → devuelve la sesión ABC123
POST /rest/v1/sesiones                    → crea una nueva sesión
```

Los **filtros** siguen la sintaxis `campo=operador.valor`:
- `eq.` — igual (equal)
- `gt.` — mayor que
- `lt.` — menor que
- `like.` — LIKE de SQL

#### 3. Storage — Almacenamiento de archivos

El Storage de Supabase es compatible con la API de Amazon S3. Los archivos
se organizan en **buckets** (contenedores) y dentro de ellos en rutas de
directorio arbitrarias.

```
Ruta: POST /storage/v1/object/sesiones/ABC123/firma.png
      ↑ bucket        ↑ carpeta (código) ↑ nombre del archivo
```

#### 4. Autenticación con JWT

La `anon key` (clave anónima) es un **JWT** (JSON Web Token): un token
criptográficamente firmado que identifica al cliente como "anónimo"
(sin autenticación de usuario). El servidor verifica la firma del token
sin necesidad de consultar una base de datos.

```
eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.
eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InByb3llY3RvIiwicm9sZSI6ImFub24ifQ.
<firma>
```

La estructura de un JWT son 3 partes en Base64 separadas por puntos:
`header.payload.signature`. El payload decodificado contiene `"role": "anon"`,
que PostgreSQL usa en las políticas RLS.

#### 5. Row Level Security (RLS)

RLS es una función de PostgreSQL que evalúa una política por cada fila
antes de permitir leer o escribir. En Supabase, el rol del JWT determina
qué políticas aplican:

```
Usuario con JWT "anon" → aplica policies FOR anon
Usuario autenticado    → aplica policies FOR authenticated
```

---

## 6. Cómo fluyen los datos dentro de la app

### Flujo de guardado de sesión

```
Usuario hace clic "Guardar sesión"
        │
        ↓
observeEvent(input$btn_guardar_sesion)
        │
        ├─ Construye meta_inputs desde los inputs del formulario
        │
        ↓
sb_guardar_sesion(meta_inputs, rv$actividades, firma_path, img_tmp_dir)
        │
        ├─ 1. Genera código único de 6 caracteres
        │     └─ Verifica en Supabase que no exista (GET /rest/v1/sesiones)
        │
        ├─ 2. Serializa actividades → elimina rutas locales, guarda solo basename
        │
        ├─ 3. POST /rest/v1/sesiones  →  inserta en PostgreSQL
        │
        ├─ 4. POST /storage/v1/object/sesiones/{codigo}/firma.png
        │
        └─ 5. POST /storage/v1/object/sesiones/{codigo}/act01_img01.jpg
               ...
        │
        ↓
Muestra modal con el código al usuario
```

### Flujo de carga de sesión

```
Usuario ingresa código + hace clic "Cargar sesión"
        │
        ↓
observeEvent(input$btn_cargar_sesion)
        │
        ↓
sb_cargar_sesion(codigo, img_tmp_dir)
        │
        ├─ 1. GET /rest/v1/sesiones?codigo=eq.ABC123  →  lee datos de PostgreSQL
        │
        ├─ 2. GET /storage/v1/object/sesiones/ABC123/firma.png  → descarga a /tmp/
        │
        ├─ 3. GET /storage/v1/object/sesiones/ABC123/act01_img01.jpg  → descarga
        │
        └─ 4. Devuelve lista con meta + actividades + firma_path (rutas locales)
        │
        ↓
App actualiza rv$actividades, inputs del formulario → UI se reconstruye
```

---

## 7. Conceptos clave de R/Shiny usados aquí

### El operador pipe `|>`

```r
request(url) |>
  req_headers(...) |>
  req_method("POST") |>
  req_perform()
```

El pipe pasa el resultado de la expresión anterior como **primer argumento**
de la siguiente función. Es equivalente a escribir funciones anidadas:
`req_perform(req_method(req_headers(request(url), ...), "POST"))`, pero
mucho más legible. En R base (≥ 4.1) es `|>`. En el tidyverse es `%>%`.

### Operador de coalescencia nula `%||%`

```r
`%||%` <- function(x, y) if (is.null(x) || length(x) == 0) y else x

# Uso:
act_json$tipo %||% "otro"  # si tipo es NULL, usar "otro"
```

Este operador, definido en `supabase.R`, devuelve el valor de la derecha si
el de la izquierda es NULL o vacío. Es un patrón muy común en R funcional.

### `tryCatch` — Manejo de errores

```r
tryCatch({
  dims <- if (ext == "png") dim(png::readPNG(img_path)) else ...
  list(h = d[1], w = d[2])
}, error = function(e) NULL)
```

`tryCatch` captura errores para que la app no se caiga si una imagen está
corrupta o no se puede leer. Es el equivalente de `try/except` en Python.

### `withProgress` — Barra de progreso

```r
withProgress(message = "Guardando sesión...", value = 0.2, {
  res <- sb_guardar_sesion(...)
  setProgress(1.0)
})
```

Muestra una barra de progreso mientras se ejecuta una operación lenta
(como subir imágenes a Supabase). Imprescindible para dar feedback visual
al usuario en operaciones de red.

### `downloadHandler` — Descargar archivos

```r
output$descargar <- downloadHandler(
  filename = function() paste0("informe_", Sys.Date(), ".docx"),
  content  = function(file) {
    doc <- generar_docx(meta, rv$actividades)
    print(doc, target = file)
  }
)
```

`downloadHandler` es el mecanismo de Shiny para que el usuario pueda
descargar un archivo generado dinámicamente. La función `content` recibe
la ruta temporal donde Shiny espera que el archivo sea escrito.

---

## 8. Variables de entorno y seguridad

### ¿Por qué no escribir las credenciales directamente en el código?

```r
# IDEAL: leer desde variable de entorno
sb_url <- Sys.getenv("SUPABASE_URL")
sb_key <- Sys.getenv("SUPABASE_ANON_KEY")
```

Si las credenciales están en el código y el código se sube a GitHub,
cualquier persona con acceso al repositorio puede acceder a tu base de datos.
Las variables de entorno permiten que las credenciales existan solo en la
máquina donde corren (en `.Renviron` localmente).

### Caso especial: la `anon key` de Supabase es pública por diseño

A diferencia de una contraseña de base de datos, la `anon key` de Supabase
es un JWT diseñado para ser expuesto en el cliente (similar a una API key
pública de Google Maps). La seguridad real la provee **Row Level Security**
en el servidor PostgreSQL, no la ocultación de la clave.

Por esto, en `supabase.R` se implementó un fallback hardcodeado que permite
que la app funcione en shinyapps.io sin necesidad de configurar variables
de entorno en el panel (que no está disponible en el plan gratuito):

```r
sb_url <- function() {
  v <- Sys.getenv("SUPABASE_URL", unset = "")
  if (nchar(v) > 0) v else SB_URL_DEFAULT  # fallback hardcoded
}
```

### `.gitignore` y `.rscignore`

El archivo `.Renviron` **nunca** debe subirse a Git. Se agrega a `.gitignore`:
```
.Renviron
```

El archivo `.rscignore` le dice a `rsconnect` (el paquete para publicar en
shinyapps.io) qué archivos omitir al hacer deploy.

---

## 9. Deployment (publicar la app)

### shinyapps.io — Estado actual del proyecto

**Cuenta:** `marcelomino`
**URL de la app:** `https://marcelomino.shinyapps.io/informe-cumplimiento-uer`
**Estado:** Publicada y operativa (marzo 2026)

El plan gratuito ofrece 5 aplicaciones y 25 horas/mes de uso activo.

```r
# Redesplegar tras hacer cambios en el código
setwd("/Users/marcelomino/Library/CloudStorage/GoogleDrive-marcelo.mo@gmail.com/My Drive/UMAG/09_Apps_Web/app_informe_cumplimiento")

rsconnect::deployApp(
  appName  = "informe-cumplimiento-uer",
  appFiles = c("app.R", "supabase.R", "Logo UMAG COLOR.png")
)
```

> **Nota sobre variables de entorno:** shinyapps.io en el plan gratuito
> no expone la sección "Environment Variables" en la UI. Las credenciales
> de Supabase están configuradas como fallback directamente en `supabase.R`
> (lo cual es seguro porque la `anon key` es pública por diseño).

### Alternativas de deployment

| Opción | Costo | Requiere |
|--------|-------|----------|
| shinyapps.io (free) | Gratis | Solo una cuenta Posit |
| shinyapps.io (starter) | ~$13/mes | Más horas, más apps |
| Shiny Server (propio) | Gratis (open source) | Servidor Linux |
| Posit Connect | De pago | Servidor corporativo |
| Render.com | Gratis/de pago | Docker, más técnico |

---

## 10. Áreas de estudio recomendadas

Basado en las tecnologías de este proyecto, estas son las áreas prioritarias
para profundizar, ordenadas de más a menos relevante para el trabajo actual:

### Nivel 1 — Fundamentos directamente aplicables

#### R y tidyverse
- **Recursos:** [R for Data Science (Hadley Wickham)](https://r4ds.hadley.nz/) — libro completo y gratuito
- **Temas clave:** pipes, funciones, listas, purrr (map/lapply), manejo de strings con stringr
- **Por qué:** Es la base de todo el proyecto. Dominar listas anidadas y purrr hace el código más limpio.

#### Shiny — Reactividad avanzada
- **Recursos:** [Mastering Shiny (Hadley Wickham)](https://mastering-shiny.org/) — libro completo y gratuito
- **Temas clave:**
  - `reactive()` vs `reactiveValues()` — cuándo usar cada uno
  - `observeEvent()` vs `observe()` — diferencias y casos de uso
  - Módulos de Shiny — encapsular partes de la app en módulos reutilizables
  - `req()` — validar que inputs existan antes de usarlos
  - Debugging en Shiny (browser(), reactlog)
- **Por qué:** La base del proyecto. Los módulos son el siguiente paso natural.

#### SQL y PostgreSQL
- **Recursos:** [PostgreSQL Tutorial](https://www.postgresqltutorial.com/)
- **Temas clave:**
  - SELECT, INSERT, UPDATE, DELETE
  - WHERE, JOIN, GROUP BY
  - Tipos de datos: TEXT, INTEGER, JSONB, TIMESTAMPTZ
  - Índices (para acelerar consultas)
  - Row Level Security (RLS)
  - Funciones JSONB: `->`, `->>`, `jsonb_set()`
- **Por qué:** Supabase usa PostgreSQL. Saber SQL permite hacer consultas
  más complejas, crear vistas, automatizaciones con triggers.

### Nivel 2 — Ampliar capacidades de la app

#### APIs REST y HTTP
- **Recursos:** [HTTP: The Definitive Guide](https://www.oreilly.com/library/view/http-the-definitive/1565925092/) (libro) o tutoriales de MDN Web Docs
- **Temas clave:**
  - Métodos: GET, POST, PUT, PATCH, DELETE
  - Códigos de estado: 200, 201, 400, 401, 403, 404, 500
  - Headers: Content-Type, Authorization, Accept
  - Autenticación: Bearer tokens, API keys, OAuth 2.0
  - JSON como formato de intercambio
- **Por qué:** Todo lo que hace `supabase.R` es hablar con una API REST. Entender
  HTTP hace que puedas integrar cualquier servicio externo (Google, OpenAI, etc.)

#### httr2 en profundidad
- **Recursos:** [Documentación oficial de httr2](https://httr2.r-lib.org/)
- **Temas clave:**
  - `req_retry()` — reintentos automáticos ante errores de red
  - `req_throttle()` — limitar la tasa de peticiones
  - `req_cache()` — cachear respuestas
  - Autenticación OAuth 2.0 con httr2
  - `req_perform_iterative()` — paginación automática

#### officer y flextable avanzados
- **Recursos:** [Documentación de officer](https://davidgohel.github.io/officer/), [Documentación de flextable](https://ardata-fr.github.io/flextable-book/)
- **Temas clave:**
  - Usar un `.docx` existente como plantilla (`read_docx("plantilla.docx")`)
  - Cursor y navegación por el documento
  - Estilos de Word
  - Tablas complejas con flextable (celdas combinadas, formato condicional)
  - Generar presentaciones PowerPoint con `officer`

### Nivel 3 — Arquitectura y buenas prácticas

#### Módulos de Shiny
- **Por qué es importante:** Cuando la app crece, es difícil mantener todo en
  un solo archivo. Los módulos permiten encapsular UI + Server en unidades
  independientes y reutilizables.
- **Ejemplo aplicado:** El formulario de actividades podría ser un módulo,
  la gestión de sesiones otro módulo.

```r
# Ejemplo de módulo
actividadUI <- function(id) {
  ns <- NS(id)
  tagList(
    textAreaInput(ns("desc"), "Descripción"),
    actionButton(ns("agregar"), "Agregar")
  )
}

actividadServer <- function(id) {
  moduleServer(id, function(input, output, session) {
    # lógica del módulo
  })
}
```

#### Git y control de versiones
- **Recursos:** [Pro Git (libro gratuito)](https://git-scm.com/book/es/v2)
- **Temas clave:** init, add, commit, push, pull, branches, merge, .gitignore
- **Por qué:** El proyecto actualmente no usa Git. Usar Git (con un repo en
  GitHub) permite: historial de cambios, colaboración, recuperación ante errores,
  deploy automático.

#### Seguridad en aplicaciones web
- **Temas clave:**
  - Nunca exponer credenciales en el código
  - HTTPS siempre en producción
  - Validar y sanitizar inputs del usuario
  - Principio de menor privilegio (usar la clave anon solo cuando es suficiente)
  - Row Level Security para proteger datos por usuario
  - Rate limiting para evitar abuso de la API

### Nivel 4 — Expansión del stack tecnológico

#### JavaScript / HTML / CSS básico
- **Recursos:** [MDN Web Docs](https://developer.mozilla.org/es/)
- **Por qué:** Shiny genera HTML. Entender HTML/CSS te permite personalizar
  la interfaz más allá de lo que bslib ofrece. Con `tags$` en Shiny puedes
  escribir HTML directamente.

#### Docker (para deployment avanzado)
- **Recursos:** [Docker Getting Started](https://docs.docker.com/get-started/)
- **Por qué:** Para publicar en servidores propios, Docker empaqueta la app
  con todas sus dependencias, garantizando que funcione igual en cualquier
  servidor.

#### Supabase avanzado
- **Temas clave:**
  - Authentication — usuarios con email/password, Magic Link, OAuth (Google, GitHub)
  - Edge Functions — lógica del servidor en JavaScript/Deno
  - Realtime — actualizar la UI automáticamente cuando cambian datos en la BD
  - Postgres Functions y Triggers — lógica en la base de datos
  - Supabase CLI — gestión del proyecto desde terminal

---

## Glosario rápido

| Término | Significado |
|---------|-------------|
| API | Interfaz de programación de aplicaciones — forma estándar de que sistemas se comuniquen |
| REST | Estilo arquitectural para APIs usando HTTP |
| JSON | Formato de texto para intercambiar datos estructurados |
| JSONB | JSON binario en PostgreSQL — indexable y consultable |
| JWT | JSON Web Token — token firmado criptográficamente para autenticación |
| RLS | Row Level Security — control de acceso a nivel de fila en PostgreSQL |
| BaaS | Backend as a Service — plataforma que provee backend sin administrar servidores |
| YAML | Formato de configuración legible por humanos |
| Reactividad | Paradigma donde las salidas se actualizan automáticamente cuando cambian las entradas |
| Pipe `|>` | Operador que encadena funciones pasando el resultado de una como primer argumento de la siguiente |
| Deploy | Publicar una aplicación en un servidor para que sea accesible por otros |
| Variable de entorno | Variable del sistema operativo usada para configuración sensible |

---

*Documento generado el 24 de marzo de 2026 — Unidad de Estudios Regionales, UMAG*
