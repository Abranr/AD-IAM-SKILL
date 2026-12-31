# Solicitud de cambio IAM: {{título}}

**Número:** {{id}}  **Solicitante:** {{nombre}}  **Ejecutor:** {{nombre}}  **Ventana:** {{fecha y hora}}  **Riesgo:** {{Bajo | Medio | Alto}}

## Qué cambia y por qué

{{Dos o tres líneas.}}

| Objeto (DN, SID o Id) | Valor actual | Valor nuevo |
|------------------------|--------------|-------------|

## Impacto

- **Afecta a:** {{usuarios, sistemas}}
- **Cómo se notaría un fallo:** {{síntoma}}
- **Dependencias revisadas:** {{lista}}
- **Reversible:** {{Sí | No: explicar}}

## Requisitos previos

- [ ] Copia o exportación del estado actual en {{ubicación}}
- [ ] Prueba con `-WhatIf` o en laboratorio, resultado adjunto
- [ ] Acceso de emergencia verificado
- [ ] Interesados avisados

## Pasos

| # | Acción | Responsable | Verificación |
|---|--------|-------------|--------------|

## Reversión

**Se revierte si:** {{condición concreta}}  **Tiempo estimado:** {{minutos}}

1. {{paso}}

## Aprobaciones

| Rol | Nombre | Fecha |
|-----|--------|-------|

## Cierre

- **Resultado:** {{Correcto | Parcial | Revertido}}
- **Evidencia:** {{antes y después}}
- **Pendientes:** {{lista}}

*Para autorizar y dejar trazable un cambio puntual y reversible sobre AD/Entra ID. Si el cambio real es no poder cumplir un estándar de forma sostenida, no es esto: ver [excepcion-politica.md](excepcion-politica.md). Si el cambio es un alta, mover o baja de identidad, usar [alta-baja-usuario.md](alta-baja-usuario.md) en su lugar.*
