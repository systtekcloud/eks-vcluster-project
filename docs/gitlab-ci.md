# GitLab CI/CD Pipeline Architecture
Este documento detalla el comportamiento, estructura técnica y flujo de los trabajos (jobs) que componen la canalización de integración y despliegue continuo (CI/CD) para el proyecto *EKS Monitoring*.

## Estructura Modular
La pipeline está diseñada por dominios funcionales. En el archivo raíz, `.gitlab-ci.yml`, se definen las configuraciones globales, las etapas y el bloque de autenticación central, mientras que todo el ciclo de vida de los componentes se importa utilizando `include:`

```yaml
include:
  - local: .gitlab/ci/terraform.yml
  - local: .gitlab/ci/helm.yml
  - local: .gitlab/ci/verify.yml
```

Las etapas de la pipeline están ordenadas de izquierda a derecha:
1. `validate`
2. `plan`
3. `deploy-infra`
4. `deploy-monitoring`
5. `verify`

---

## 🔀 Gestión Multi-Entorno Dinámica (DEPLOY_ENV)
La pipeline implementa un enrutamiento inteligente basado en ramas (`main`, `pre`, `dev`). Utilizando el bloque `workflow:rules` en la raíz de `.gitlab-ci.yml`, se fija globalmente la variable `$DEPLOY_ENV` a su entorno representativo (`pro`, `pre`, `dev`).

Esta estandarización permite que todos los contextos del pipeline se alineen automáticamente de forma nativa e independiente de código condicional Bash complejo:
1. **Entornos unificados en GitLab**: Todas las capas (Terraform, Helm, etc.) se agrupan en los mismos entornos lógicos dentro del menú `Deployments > Environments` gracias a la instrucción global `environment: name: $DEPLOY_ENV`.
2. **Nombres de clúster consistentes**: Los trabajos y verificaciones de Helm operan inyectando `--name lab02-eks-monitoring-${DEPLOY_ENV}`, aislando con garantías la capa de monitorización de modo que nunca afecte al clúster equivocado.
3. **Archivos Helm sobreescritos**: Helm llama dinámicamente a archivos como `values-${DEPLOY_ENV}.yaml`, facilitando pasar variables customizadas como cuotas de almacenamiento y configuraciones de Prometheus adaptadas entre producción y desarrollo.

---

## Estrategia de Autenticación (`.aws_oidc_auth`)
A lo largo de todos los jobs que interactúan con AWS (tanto Terraform, como Helm y `kubectl`), se emplea una plantilla heredable (`extends: .aws_oidc_auth`). 

Esta plantilla utiliza la **Federación OIDC de GitLab** para intercambiar un token criptográfico generado por GitLab CI por permisos temporales de acceso a AWS. Gracias a este enfoque, **no existen credenciales estáticas de AWS ni claves IAM** comprometidas como secretos en GitLab, aumentando drásticamente la seguridad.

---

## 🏗️ 1. Infraestructura como Código (`terraform.yml`)
Esta sección se encarga del despliegue del AWS EKS, VPCs, Roles, etc.
Utiliza imágenes `hashicorp/terraform:1.10`.

- **`terraform:validate`**: Verifica el correcto formato del código y la validez sintáctica de los módulos. Es ágil y falla rápido en las *Merge Requests*.
- **`terraform:plan`**: Construye el plan predictivo interactivo dependiendo de la rama origen (asigna automáticamente `dev`, `pre` o `pro`). Descarga y almacena los artefactos `tfplan` que son guardados temporalmente entre contenedores.
- **`terraform:apply`**: Requiere intervención manual (`when: manual`). Aplica e instancia los recursos de hardware contra AWS desplegando el archivo `tfplan` garantizando que solo lo revisado sea desplegado y conectándolo al sistema nativo de *"Environments"* de GitLab.

---

## ☸️ 2. Despliegue en Kubernetes (`helm.yml`)
Una vez provisto el clúster de EKS subyacente, entra en ejecución Helm para instalar la capa de observabilidad.
Utiliza la imagen `alpine/helm:3.16`.

- **`helm:lint`**: Comprueba la validez de los ficheros Chart, el *rendering* de plantillas a través de `helm template` e intenta cazar problemas conceptuales en los manifiestos antes de afectar el clúster. 
- **`helm:deploy`**: Toma dependencia estricta (`needs`) de que el apply de terraform fue exitoso. Inicia sesión en kubernetes descargando el contexto de EKS y despliega/actualiza de manera idempotente la *release* `monitoring` (Prometheus, Grafana y alertmanager) bajo el namespace `monitoring`. Emplea un timeout de 10 minutos para dar margen en levantamientos lentos.

---

## 🔍 3. Tests Post-despliegue (`verify.yml`)
Verificación *End-to-End* programática dentro del clúster con imagen `bitnami/kubectl:1.31`. Sirve como pasarela final de calidad. 

- **`verify:health`**:
  - Espera un estado condicional de éxito en los pods (`kubectl wait --for=condition=Ready pods --all`).
  - Lanza micro-pods temporales `curl` para confirmar que los servidores de Grafana y Prometheus responden `200 OK` en sus API de estado internas.
- **`verify:metrics`**:
  - Va un paso más allá del binario: ejecuta consultas contra el Endpoint de Prometheus de forma interna para asertar que hay *targets activos* (que han sido detectados en Kubernetes) y que métricas vivas como `kube-state-metrics` están devolviendo arreglos vectoriales en las consultas.
