# Certificados: inscripción, renovación y ML-DSA

Seguridad de la CA y plantillas (ESC) en [adcs-adfs-adlds.md](adcs-adfs-adlds.md).

## Autoinscripción

1. GPO, equipo y, si procede, usuario: `Directivas > Configuración de Windows > Configuración de seguridad > Directivas de clave pública > Cliente de Servicios de certificados - Inscripción automática`: habilitada, con renovación y actualización de plantillas.
2. En la plantilla, el grupo piloto necesita **Leer, Inscribir e Inscripción automática**.
3. La plantilla debe estar **publicada** en la CA.
4. Prueba con la identidad real, nunca con la de un administrador.

```powershell
gpupdate /force
certutil -pulse                              # lanza la autoinscripción
Get-ChildItem Cert:\LocalMachine\My | Select-Object Subject, NotAfter, HasPrivateKey, Thumbprint
```

Ninguno de esos comandos arregla una ACL incorrecta, una plantilla sin publicar o una CA inaccesible.

## Diagnóstico por etapas

Empieza por la primera etapa que no puedas demostrar. Ampliar permisos de la plantilla "a ver si funciona" puede abrir una vía de emisión no autorizada.

| Etapa | Pregunta | Evidencia |
|-------|----------|-----------|
| Directiva | ¿La identidad llega a la directiva de inscripción? | `gpresult`, registro CertificateServicesClient |
| Plantilla | ¿Publicada, legible y compatible? | `certutil -CATemplates`, ACL |
| Clave | ¿El proveedor permite crear la clave? | Error de `certreq`, TPM o HSM |
| Envío | ¿Alcanza la CA por RPC, CES o NDES? | Cortafuegos, IIS, TLS |
| Decisión | ¿La CA emitió, dejó pendiente o denegó? | Solicitudes pendientes y con error en la CA |
| Recuperación | ¿Misma CA e identificador de solicitud? | `certreq -retrieve` |
| Instalación | ¿Almacén correcto y con clave privada? | Icono de llave, `HasPrivateKey` |
| Activación | ¿El servicio usa el certificado nuevo? | Huella digital en una conexión real |

## Solicitud manual con certreq

```powershell
certreq -new request.inf request.req                                # genera la clave en este equipo
certreq -submit -config "CA01\Contoso-CA" request.req emitido.cer
certreq -retrieve -config "CA01\Contoso-CA" <id> emitido.cer        # si quedó pendiente
certreq -accept emitido.cer                                         # en el MISMO equipo que creó la clave
```

En el INF: `MachineKeySet = TRUE` para servicios, `Exportable = FALSE`, RSA de 3072 bits. El SAN se indica solo si la plantilla permite que el solicitante lo defina; esa combinación con EKU de autenticación de cliente es ESC1.

## Renovar y reemplazar

- Renovar o publicar una plantilla que sustituye a otra **no** desactiva el certificado anterior ni cambia el enlace en IIS, RDP, LDAPS o NPS.
- Orden: emitir, enlazar, comprobar la huella en uso, revocar el antiguo, publicar CRL, inventariar.

## Firmas poscuánticas (ML-DSA) en AD CS

| Conjunto | Nivel NIST | Clave pública | Firma |
|----------|-----------|---------------|-------|
| ML-DSA-44 | 2 | 1 312 bytes | 2 420 bytes |
| ML-DSA-65 | 3 | 1 952 bytes | 3 309 bytes |
| ML-DSA-87 | 5 | 2 592 bytes | 4 627 bytes |

- Sirve para **firmar**, no para cifrar ni acordar claves.
- El tamaño lo fija el conjunto: elige el menor que cumpla el nivel exigido y prueba el paquete más grande en el cliente más antiguo.
- Windows muestra `NoHash` en la solicitud: es lo normal en modo puro.
- Es terreno nuevo: confirma versiones compatibles de cliente y servidor antes de pasar de un piloto con `microsoft_docs_search(query="AD CS ML-DSA post-quantum supported Windows versions")`.

## Fuentes

- https://learn.microsoft.com/training/modules/certificate-autoenrollment/
- https://learn.microsoft.com/training/modules/certificate-services-post-quantum-certificate-chain/
