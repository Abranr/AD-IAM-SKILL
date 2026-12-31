# AD CS, AD FS y AD LDS

Autoinscripción, `certreq`, renovación y ML-DSA: [certificados-inscripcion.md](certificados-inscripcion.md).

## AD CS

La CA empresarial es Tier 0: puede emitir un certificado que autentica como cualquier usuario.

Diseño habitual: CA raíz sin conexión (no unida al dominio) y CA emisora empresarial. CRL accesible y vigente: una CRL caducada detiene inicio con tarjeta, VPN y Wi-Fi.

```powershell
certutil -config - -ping
certutil -CATemplates                       # plantillas publicadas en la CA
certutil -getreg CA\InterfaceFlags
certutil -getreg policy\EditFlags
pkiview.msc                                 # estado de AIA y CDP
```

### Configuraciones peligrosas

La numeración ESC es de la comunidad de seguridad. Defender for Identity evalúa parte de ellas. `Get-ADCSPlantillasRiesgo.ps1` cubre las de plantilla (1 a 4, 9, 13, 15 y 17) y, con `-ObjetosPKI`, la 5; las de la CA se revisan con los comandos de arriba.

| Id | Condición | Corrección |
|----|-----------|------------|
| ESC1 | El solicitante define el sujeto, EKU de autenticación e inscripción para grupos sin privilegios | Quitar `Supply in the request`, restringir inscripción, aprobación del administrador o despublicar |
| ESC2 | EKU "Any Purpose" o sin EKU, con inscripción amplia | Restringir EKU e inscripción |
| ESC3 | Agente de inscripción abierto | Restringir y limitar agentes en la CA |
| ESC4 | ACL o propietario de la plantilla editable por no administradores | Corregir ACL y propietario |
| ESC5 | ACL de otros objetos de PKI: contenedores, `NTAuthCertificates`, objeto o equipo de la CA | Solo Tier 0 con escritura; tratar el servidor como Tier 0 |
| ESC6 | `EDITF_ATTRIBUTESUBJECTALTNAME2` activo | `certutil -setreg policy\EditFlags -EDITF_ATTRIBUTESUBJECTALTNAME2` y reiniciar certsvc |
| ESC7 | `Manage CA` o `Manage Certificates` para no administradores | Corregir ACL de la CA |
| ESC8 | Inscripción web (certsrv, CES) sin HTTPS ni EPA | Quitar el rol web o exigir HTTPS y EPA |
| ESC9 | Plantilla con `CT_FLAG_NO_SECURITY_EXTENSION` (0x80000): emite sin extensión SID | Quitar la marca |
| ESC10 | Asignación débil permitida en los DC o en Schannel | Asignación fuerte exigida; revisar `CertificateMappingMethods` de Schannel |
| ESC11 | RPC sin cifrado | `certutil -setreg CA\InterfaceFlags +IF_ENFORCEENCRYPTICERTREQUEST` y reiniciar certsvc |
| ESC13 | Directiva de emisión vinculada a un grupo (`msDS-OIDToGroupLink`): el certificado otorga el grupo sin figurar como miembro | Quitar el vínculo o restringir la inscripción; incluirlo en la revisión de grupos |
| ESC14 | `altSecurityIdentities` débil, o editable por no administradores | Asignaciones fuertes y ACL corregida |
| ESC15 | CVE-2024-49019 sin parche, plantilla de esquema 1 con sujeto en la solicitud | Actualizar la CA y restringir plantillas |
| ESC16 | La CA tiene la extensión SID en `DisableExtensionList`: afecta a **todo** lo que emite | `certutil -getreg policy\DisableExtensionList`; quitar 1.3.6.1.4.1.311.25.2 y reiniciar certsvc |
| ESC17 | Sujeto en la solicitud, EKU de autenticación de **servidor** e inscripción amplia: permite suplantar servidores TLS, por ejemplo WSUS | Restringir inscripción o exigir aprobación |

Trampa: cambiar el EKU de una plantilla ESC1 de cliente a servidor no la arregla, la convierte en ESC17. La corrección es quitar el sujeto en la solicitud o limitar quién inscribe.

`msPKI-Enrollment-Flag` es una máscara de bits: para exigir aprobación escribe el valor actual `-bor 2`, no `2`, o se pierden las demás opciones.

Antes de cambiar una plantilla, busca quién la usa (certificados emitidos por plantilla en la consola de la CA). Los comandos `-setreg` son cambios de producción.

### Asignación fuerte de certificados (KB5014754)

- Los DC rechazan certificados sin asignación fuerte. `StrongCertificateBindingEnforcement` ya no se admite como vía de escape.
- Es fuerte: la extensión SID (OID 1.3.6.1.4.1.311.25.2) que agrega una CA empresarial actualizada, o `altSecurityIdentities` con `X509IssuerSerialNumber`, `X509SKI` o `X509SHA1PublicKey`.
- Síntoma: evento 39 de Kdcsvc en el DC. Casos frecuentes: SCEP o PKCS de Intune, CA de terceros, NDES.
- Las actualizaciones de octubre de 2026 (CVE-2026-69802) hacen que NDES rechace por defecto solicitudes con SID: `microsoft_docs_fetch(url="https://learn.microsoft.com/windows-server/identity/ad-cs/configure-ndes-sid-certificate-requests")`.

### Auditoría de la CA

`certutil -setreg CA\AuditFilter 127`, reiniciar certsvc y activar la subcategoría Certification Services (correcto y error). Eventos: 4886 solicitud, 4887 emisión, 4882 permisos de la CA, 4885 filtro de auditoría, 4890 configuración del administrador de certificados.

### Copia

Base de datos y clave privada (`Backup-CARoleService`), clave de registro `HKLM\SYSTEM\CurrentControlSet\Services\CertSvc\Configuration` y `CAPolicy.inf`. La clave privada se guarda como secreto de Tier 0.

## AD FS

- Recomendación actual de Microsoft: migrar las aplicaciones a Entra ID y pasar los dominios federados a autenticación administrada. Así desaparece la clave de firma de tokens como objetivo.
- Si se mantiene: servidores y certificado de firma en Tier 0, WAP en la DMZ, bloqueo inteligente de extranet, gMSA como cuenta de servicio.
- Supervisa certificados: `Get-AdfsCertificate` y `Get-AdfsProperties | Select-Object AutoCertificateRollover`.
- Alertas en Entra: "Set federation settings on domain", "Set domain authentication", "Add unverified domain".
- `microsoft_docs_search(query="Migrate from federation to cloud authentication")`

## AD LDS

Directorio LDAP independiente para aplicaciones, sin dominio, GPO ni Kerberos propio. Úsalo para no extender el esquema de AD DS por una aplicación. Varias instancias por servidor, cada una con su puerto y esquema. Herramientas: `adaminstall`, `ldp`, ADSI Edit y el módulo ActiveDirectory con `-Server host:puerto`.

## Fuentes

- https://learn.microsoft.com/defender-for-identity/security-posture-assessments/certificates
- https://learn.microsoft.com/openspecs/windows_protocols/ms-crtd/ec71fd43-61c2-407b-83c9-b52272dec8a1
- https://github.com/jakehildreth/Locksmith
- https://support.microsoft.com/topic/kb5014754-certificate-based-authentication-changes-on-windows-domain-controllers-ad2c23b0-15d8-4340-a468-4d4f3b188f16
