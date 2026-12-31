<h1 align="center">
  <img src="assets/icons/shield.png" width="48" alt=""><br>
  Microsoft Active Directory e IAM — skill para Claude
</h1>

<p align="center">
  <img src="assets/badges/licencia.svg" alt="Licencia">
  <img src="assets/badges/enfoque.svg" alt="Enfoque">
  <img src="assets/badges/powershell.svg" alt="PowerShell">
  <img src="assets/badges/scripts.svg" alt="Scripts">
</p>

Skill de [Claude](https://claude.ai) (Anthropic) para administrar, diseñar, auditar, endurecer y remediar identidades en **Microsoft Active Directory** y **Entra ID**, y para cubrir la función completa de **IAM** (arquitectura, estándares, IGA, PIM/PAM, mínimo privilegio, respuesta a incidentes, y más).

> <img src="assets/icons/lock.png" width="16" valign="middle" alt=""> **Enfoque defensivo, no de explotación.** Todo lo que lee o cambia AD está pensado para auditoría, diagnóstico, endurecimiento y remediación — no para pruebas de intrusión. Solo los scripts de [`cambios/`](sample_codes/cambios/) modifican AD, y siempre piden confirmación explícita (vista previa con `-WhatIf` antes de aplicar). Todo lo demás es de solo lectura.

---

## <img src="assets/icons/package.png" width="26" valign="middle" alt=""> Instalar en Claude

1. Clona este repo o descárgalo como ZIP desde GitHub, y comprime la carpeta (sin `.git`) en un archivo `.skill` (un `.skill` es solo un `.zip` renombrado, con `SKILL.md` en la raíz).
2. En Claude (claude.ai o Claude Code), sube ese archivo como skill nueva, o pide que la cargue directamente desde la carpeta del repo.
3. Claude la activa sola al mencionar Active Directory, AD, GPO, `repadmin`, `krbtgt`, Entra ID, IAM, PIM, SSO, MFA, o al escribir PowerShell de `ActiveDirectory`/Graph.

📄 Detalle completo en [`SKILL.md`](./SKILL.md).

---

## <img src="assets/icons/folders.png" width="26" valign="middle" alt=""> Qué trae

| | Carpeta | Contenido |
|---|---------|-----------|
| 📘 | [`references/`](references/) | ~40 documentos de referencia: arquitectura, Tier 0, Kerberos, AD CS/AD FS, hardening, Entra ID, PIM, respuesta a incidentes, herramientas de la comunidad y de código abierto, formación/Learn, etc. |
| 📋 | [`assets/`](assets/) | Plantillas listas para entregar: evaluación de integración, estándar de autenticación, runbook de baja, matriz de controles, línea base, etc. |
| 🚀 | [`sample_codes/getting-started/`](sample_codes/getting-started/) | Primer script para tener una foto del bosque/dominio. |
| <img src="assets/icons/search.png" width="20" alt=""> | [`sample_codes/common-patterns/`](sample_codes/common-patterns/) | ~30 scripts de solo lectura: grupos privilegiados, cuentas de riesgo, DCSync, Kerberos RC4, delegaciones, AD CS, GPO, hardening con informe HTML, Entra ID (roles, acceso condicional, MFA, apps de riesgo), Azure RBAC, etc. |
| <img src="assets/icons/tools.png" width="20" alt=""> | [`sample_codes/sin-modulo-rsat/`](sample_codes/sin-modulo-rsat/) | Los mismos informes (administradores, cuentas de riesgo, inventario de usuarios/equipos/OU/GPO) en versión que **no** requiere el módulo PowerShell `ActiveDirectory`: solo `dsquery`, `dsget`, `net`, `ldifde`, `nltest`, `wevtutil`, para un equipo sin RSAT. |
| ⚠️ | [`sample_codes/cambios/`](sample_codes/cambios/) | Los únicos scripts que escriben en AD/Entra. Con `-WhatIf` por defecto y confirmación explícita antes de aplicar. |

💡 Cada `.ps1` trae un `.bat` del mismo nombre para ejecutarlo con doble clic sin abrir PowerShell manualmente.

---

## ✅ Requisitos

- 🖥️ Para `sample_codes/common-patterns/`, `getting-started/` y `cambios/`: PowerShell con el módulo `ActiveDirectory` (RSAT) en un equipo unido al dominio; `GroupPolicy` para los scripts de GPO.
- 🪶 Para `sample_codes/sin-modulo-rsat/*-CMD.bat`: ningún módulo — solo las herramientas que trae Windows por defecto.
- 🔑 Permisos de lectura en AD para consultar; para los scripts de `cambios/`, permisos de escritura y aprobación explícita del cambio.

---

## <img src="assets/icons/compass.png" width="26" valign="middle" alt=""> Función IAM cubierta

| | Área |
|---|------|
| 🏗️ | Arquitectura IAM, evaluación e integración de aplicaciones (OIDC, SAML, SCIM) |
| 📐 | Estándares de autenticación, autorización, sesiones y privilegios |
| 🤖 | IGA, conectores, agentes, altas y bajas |
| 🎚️ | Mínimo privilegio, privilegio temporal, PAM |
| ⚙️ | Línea base, control de cambios, mantenimiento |
| 🩹 | Vulnerabilidades de identidad: prioridad, corrección y reversión |
| 🚨 | Respuesta a incidentes, indicios de compromiso, contención |
| ☁️ | Entra ID: PIM, acceso condicional, MFA, Azure RBAC |

---

## <img src="assets/icons/lock.png" width="26" valign="middle" alt=""> Seguridad

- Ningún script aquí incluye contraseñas, claves ni tokens reales — lo que parece una credencial en el código es siempre un nombre de parámetro, un patrón de búsqueda (por ejemplo, detectar `cpassword` en SYSVOL) o un dato de ejemplo marcado como `(DEMO)`.
- Las herramientas de terceros mencionadas en `references/` son solo enlaces con licencia y precauciones — no se redistribuye su código aquí.
- 🐛 ¿Encontraste un problema de seguridad o una recomendación desactualizada? Abre un issue.

---

## 🤝 Contribuciones

Cualquiera es libre de contribuir: agregar un script, corregir uno existente, sumar una referencia o mejorar la documentación. Para proponer un cambio, abre un *pull request*; para reportar un error o pedir algo que falta, abre un *issue*. No hace falta pedir permiso antes.

---

## <img src="assets/icons/license.png" width="26" valign="middle" alt=""> Licencia

[MIT](./LICENSE) — úsalo, adáptalo y compártelo libremente.
