# Arquitectura IAM e integración de aplicaciones

Funciones 1 y 3.

## Capas

| Capa | Responsabilidad | Componentes Microsoft | Pregunta que debe responder |
|------|-----------------|-----------------------|------------------------------|
| Fuente autoritativa | Quién existe y en qué estado | RR. HH., registro de externos | ¿Qué sistema manda sobre cada atributo? |
| Directorio | Identidades y grupos | AD DS, Entra ID | ¿Dónde se crea cada objeto? |
| Sincronización | Coherencia entre directorios | Connect Sync o Cloud Sync | ¿Quién gana ante un conflicto? |
| Autenticación | Probar la identidad | Entra ID, Kerberos, PKI, passkeys | ¿Qué nivel exige cada recurso? |
| Autorización | Qué puede hacer | Grupos, roles, acceso condicional | ¿Quién aprueba y dónde se decide? |
| Gobierno (IGA) | Ciclo de vida y certificación | Entra ID Governance | ¿Cómo se quita un acceso? |
| Privilegio (PAM) | Acceso administrativo | PIM, LAPS, PAW, bóveda | ¿Existe privilegio permanente? |
| No humanas | Servicios y agentes | gMSA, dMSA, identidades administradas, Agent ID | ¿Tiene propietario? |
| Observabilidad | Evidencia y detección | Registros de Entra, eventos de AD, Defender for Identity, SIEM | ¿Se vería un abuso? |

## Principios de diseño

1. Una sola fuente autoritativa por atributo.
2. Un proveedor de identidad para el inicio de sesión; las aplicaciones no guardan contraseñas.
3. El acceso se otorga por grupo o rol, con propietario y caducidad.
4. Separar administración local y de nube: comprometer un lado no debe entregar el otro.
5. El plano de control (DC, sincronización, PKI, federación, PAM, IGA) es Tier 0.
6. Diseñar la salida: baja, revocación y funcionamiento sin el proveedor de identidad.
7. Estándares abiertos antes que conectores a medida: OIDC, SAML, SCIM.

## Mantener la arquitectura

- Inventario por componente: propósito, versión, servidores, cuenta de servicio, permisos, dependencias, propietario, fin de soporte.
- Registro de decisiones: contexto, opciones, decisión, consecuencia y fecha de revisión.
- Puntos únicos de fallo: un solo servidor de sincronización, un solo agente, CA sin CRL alterna, certificado sin aviso de caducidad.
- Revisión trimestral: estado frente al diseño, componentes en fin de soporte, excepciones vencidas.

Para el diagrama: fuente autoritativa a la izquierda, directorios al centro, aplicaciones a la derecha; límites de confianza y Tier 0 marcados; cada flecha con protocolo y dirección.

## Elegir cómo se integra una aplicación

### Inicio de sesión

| Situación | Método |
|-----------|--------|
| La aplicación admite OpenID Connect u OAuth | OIDC, con código de autorización y PKCE |
| Aplicación existente sin OIDC, con SAML | SAML 2.0 |
| Local con autenticación integrada de Windows | Application Proxy con delegación restringida de Kerberos |
| Local basada en cabeceras | Application Proxy con cabeceras |
| Solo formulario web | SSO por contraseña: transitorio, registrar como excepción |
| Solo LDAP | LDAPS o LDAP firmado con cuenta de lectura mínima; plan de salida |

SAML exige una aplicación de un solo inquilino o de la galería.

### Aprovisionamiento

| La aplicación ofrece | Vía |
|----------------------|-----|
| Conector en la galería o SCIM 2.0 | Aprovisionamiento de Entra |
| Base SQL, directorio LDAP, REST o SOAP, PowerShell (local) | Agente de aprovisionamiento con ECMA Connector Host |
| Solo grupos de AD | Aprovisionar grupos a AD con Cloud Sync |
| Nada | Proceso manual con ticket, revisión periódica y fecha para cambiarlo |

SSO sin aprovisionamiento deja cuentas y sesiones vivas en la aplicación después de la baja.

## Evaluar una integración

Usa `assets/evaluacion-integracion.md`. Dictamen:

| Resultado | Cuándo |
|-----------|--------|
| **Aprobada** | Cumple todos los requisitos obligatorios |
| **Aprobada con condiciones** | Falta un requisito compensable, con responsable y fecha |
| **Rechazada** | Falla un requisito eliminatorio |

Eliminatorios propuestos (ajustar a la política): guarda contraseñas corporativas, no admite MFA ni por federación, exige Domain Admins u otro privilegio de Tier 0 sin alternativa, no permite retirar accesos, no genera registros de autenticación.

Señales de alerta: permisos de Graph de aplicación con `ReadWrite.All` o de nivel 0 (los clasifica `Get-EntraAplicacionesRiesgo.ps1`), URI de respuesta con comodines o `http`, secretos sin caducidad, cuenta de servicio compartida, mapeo por correo (cambia y se reutiliza) en lugar de un identificador inmutable, roles administrados solo dentro de la aplicación.

Pruebas de aceptación: alta, cambio de rol, baja, sesión activa tras deshabilitar, usuario sin asignar, MFA exigido, renovación del certificado de firma, acceso de emergencia sin el proveedor de identidad.

## Fuentes

- https://learn.microsoft.com/entra/identity/enterprise-apps/plan-sso-deployment
- https://learn.microsoft.com/entra/identity/app-provisioning/how-provisioning-works
- https://learn.microsoft.com/entra/id-governance/identity-governance-applications-prepare
