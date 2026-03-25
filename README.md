# Informe de Cumplimiento — UER UMAG
## Aplicación Shiny para generación automática del informe mensual

---

## Instalación (una sola vez)

### 1. Requisitos

- R ≥ 4.2 (https://cran.r-project.org)
- RStudio o Positron (recomendado)

### 2. Instalar paquetes

Abre R o RStudio y ejecuta:

```r
install.packages(c(
  "shiny", "bslib", "officer", "yaml",
  "stringr", "glue", "purrr", "lubridate"
))
```

### 3. Configurar el equipo

Edita el archivo `config/equipo.yml` con los datos de cada profesional:
- Nombre completo
- Número de convenio
- Nombre del supervisor directo

---

## Uso diario (cada mes)

### Opción A — Desde RStudio / Positron

1. Abre la carpeta del proyecto
2. Abre `app.R`
3. Haz clic en **Run App** (botón verde arriba a la derecha)

### Opción B — Desde la consola de R

```r
shiny::runApp("ruta/a/informe_cumplimiento_app")
```

### Flujo dentro de la app

1. **Sidebar izquierdo**: selecciona tu nombre → el convenio y supervisor se completan solos
2. Selecciona el **mes y año** del informe
3. Ajusta la **fecha de emisión**
4. Si hay receso universitario, escríbelo en el campo correspondiente
5. **Pestaña Actividades**: agrega cada actividad del mes
   - Selecciona el tipo
   - Escribe la descripción (cópiala de tu registro o correos)
   - Adjunta las imágenes de evidencia (capturas, fotos, etc.)
   - Haz clic en **Agregar actividad**
6. Repite el paso 5 para cada actividad
7. Haz clic en **Generar informe .docx** → se descarga automáticamente

---

## Deployment para el equipo (acceso sin instalar R)

Si quieres que el equipo acceda desde el navegador sin instalar nada:

### shinyapps.io (gratuito para equipos pequeños)

```r
install.packages("rsconnect")
rsconnect::setAccountInfo(name = "tu-cuenta",
                          token = "TOKEN",
                          secret = "SECRET")
rsconnect::deployApp("ruta/a/informe_cumplimiento_app")
```

La app queda disponible en: `https://tu-cuenta.shinyapps.io/informe_cumplimiento_app/`

### Servidor propio (UMAG)

Si la universidad tiene un servidor Shiny Server (open source):
1. Copia la carpeta de la app a `/srv/shiny-server/`
2. La app queda disponible en la red interna

---

## Estructura de archivos

```
informe_cumplimiento_app/
├── app.R              ← aplicación principal (no modificar)
├── config/
│   └── equipo.yml     ← EDITAR: datos de los profesionales del equipo
└── README.md          ← este archivo
```

---

## Solución de problemas

| Problema | Solución |
|----------|----------|
| La app no abre | Verificar que todos los paquetes están instalados |
| El .docx no se genera | Asegúrate de haber agregado al menos una actividad |
| Imágenes no aparecen en el informe | Usa solo PNG o JPG (no PDF, no HEIC) |
| Error de convenio o supervisor | Edita `config/equipo.yml` con los datos correctos |

---

## Personalización

Para cambiar el **formato del documento** (márgenes, fuentes, colores institucionales), edita la función `generar_docx()` en `app.R`. Los comentarios en el código indican qué modifica cada sección.

---

*Desarrollado por la Unidad de Estudios Regionales — Universidad de Magallanes*
