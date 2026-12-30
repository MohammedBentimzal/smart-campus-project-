pipeline {
    agent any

    options {
        skipDefaultCheckout(true)
        disableConcurrentBuilds()
        timeout(time: 40, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }

    triggers {
        githubPush()
    }

    environment {
        REGISTRY = 'acrsmartcampusd3d4e2835487.azurecr.io'
        GITOPS_URL = 'https://github.com/MohammedBentimzal/smartcampus-gitops.git'

        GITLEAKS_IMAGE = 'ghcr.io/gitleaks/gitleaks:v8.30.1'
        SEMGREP_IMAGE = 'semgrep/semgrep:1.190.0'
        TRIVY_IMAGE = 'ghcr.io/aquasecurity/trivy:0.77.0'

        CI = 'true'
        NEXT_TELEMETRY_DISABLED = '1'
    }

    stages {

        // ==========================================
        // 1. CHECKOUT
        // ==========================================

        stage('Checkout main') {
            steps {
                deleteDir()
                checkout scm

                script {
                    def sha = sh(
                        script: 'git rev-parse --short=12 HEAD',
                        returnStdout: true
                    ).trim()

                    env.IMAGE_TAG = "build-${env.BUILD_NUMBER}-${sha}"
                    currentBuild.displayName = env.IMAGE_TAG
                }

                sh '''
                    set -eu

                    echo "Checking source code..."
                    git log -1 --oneline

                    test "$(git rev-parse HEAD)" = "$(git rev-parse refs/remotes/origin/main)"

                    docker version
                    kubectl version --client

                    test -f frontend/.dockerignore
                    test -f backend/.dockerignore

                    if grep -q smartcampus-build.tar.gz backend/Dockerfile; then
                        echo "ERROR: Commit the standalone backend Dockerfile to main first."
                        exit 1
                    fi
                '''
            }
        }

        // ==========================================
        // 2. GITLEAKS - SECRET DETECTION
        // ==========================================

        stage('Security - Gitleaks') {
            steps {
                sh '''
                    set -eu
                    echo "Scanning Git history for exposed secrets..."

                    docker run --rm \
                        -v "$WORKSPACE:/path" \
                        -w /path \
                        "$GITLEAKS_IMAGE" \
                        git \
                        --redact \
                        --report-format json \
                        --report-path /path/gitleaks-report.json \
                        --exit-code 1 \
                        .
                '''
            }
        }

        // ==========================================
        // 3. SEMGREP - STATIC CODE ANALYSIS
        // ==========================================

        stage('Security - Semgrep SAST') {
            steps {
                sh '''
                    set -eu
                    echo "Running Semgrep SAST..."

                    docker run --rm \
                        -v "$WORKSPACE:/src" \
                        -w /src \
                        "$SEMGREP_IMAGE" \
                        semgrep scan \
                        --config auto \
                        --severity ERROR \
                        --error \
                        --json \
                        --json-output=/src/semgrep-report.json \
                        .
                '''
            }
        }

        // ==========================================
        // 4. TRIVY - DEPENDENCY SCAN
        // ==========================================

        stage('Security - Trivy Dependencies') {
            steps {
                sh '''
                    set -eu
                    echo "Scanning dependencies for vulnerabilities..."

                    mkdir -p "$WORKSPACE/.trivy-cache"

                    docker run --rm \
                        -v "$WORKSPACE:/path" \
                        -v "$WORKSPACE/.trivy-cache:/root/.cache/" \
                        "$TRIVY_IMAGE" \
                        fs \
                        --scanners vuln \
                        --severity HIGH,CRITICAL \
                        --exit-code 1 \
                        --format json \
                        --output /path/trivy-fs-report.json \
                        /path
                '''
            }
        }

        // ==========================================
        // 5. BACKEND TESTS
        // ==========================================

        stage('Backend Jest tests') {
            steps {
                dir('backend') {
                    sh '''
                        set -eu

                        node --version
                        npm ci
                        npm test -- --runInBand
                    '''
                }
            }
        }

        // ==========================================
        // 6. BUILD DOCKER IMAGES
        // ==========================================

        stage('Build app images') {
            steps {
                sh '''
                    set -eu

                    docker build \
                        --build-arg API_URL=http://api:8080 \
                        -t "$REGISTRY/smartcampus-frontend:$IMAGE_TAG" \
                        ./frontend

                    docker build \
                        -t "$REGISTRY/smartcampus-backend:$IMAGE_TAG" \
                        ./backend
                '''
            }
        }

        // ==========================================
        // 7. NEXT.JS API CHECK
        // ==========================================

        stage('Check Next.js API destination') {
            steps {
                sh '''
                    set -eu

                    docker run --rm \
                        --network none \
                        --entrypoint node \
                        "$REGISTRY/smartcampus-frontend:$IMAGE_TAG" \
                        -e '
                          const rules = require("./.next/routes-manifest.json").rewrites;
                          const routes = Array.isArray(rules) ? rules : Object.values(rules).flat();
                          const route = routes.find(r => r.source === "/api/:path*");

                          if (!route || route.destination !== "http://api:8080/api/:path*") {
                            throw Error("Expected the Next.js proxy to use http://api:8080/api/:path*");
                          }

                          console.log("API proxy OK");
                        '
                '''
            }
        }

        // ==========================================
        // 8. TRIVY - DOCKER IMAGE SCAN
        // ==========================================

        stage('Security - Trivy Docker Images') {
            steps {
                sh '''
                    set -eu
                    echo "Scanning SmartCampus Docker images..."

                    mkdir -p "$WORKSPACE/.trivy-cache"

                    docker run --rm \
                        -v /var/run/docker.sock:/var/run/docker.sock \
                        -v "$WORKSPACE:/path" \
                        -v "$WORKSPACE/.trivy-cache:/root/.cache/" \
                        "$TRIVY_IMAGE" \
                        image \
                        --severity HIGH,CRITICAL \
                        --exit-code 1 \
                        --format json \
                        --output /path/trivy-backend-report.json \
                        "$REGISTRY/smartcampus-backend:$IMAGE_TAG"

                    docker run --rm \
                        -v /var/run/docker.sock:/var/run/docker.sock \
                        -v "$WORKSPACE:/path" \
                        -v "$WORKSPACE/.trivy-cache:/root/.cache/" \
                        "$TRIVY_IMAGE" \
                        image \
                        --severity HIGH,CRITICAL \
                        --exit-code 1 \
                        --format json \
                        --output /path/trivy-frontend-report.json \
                        "$REGISTRY/smartcampus-frontend:$IMAGE_TAG"
                '''
            }
        }

        // ==========================================
        // 9. PUSH TO AZURE CONTAINER REGISTRY
        // ==========================================

        stage('Publish both images to ACR') {
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'smartcampus-acr',
                        usernameVariable: 'ACR_USER',
                        passwordVariable: 'ACR_PASSWORD'
                    )
                ]) {
                    sh '''
                        set +x
                        set -eu

                        umask 077
                        DOCKER_CONFIG=$(mktemp -d)
                        export DOCKER_CONFIG

                        trap 'rm -rf "$DOCKER_CONFIG"' EXIT

                        printf '%s' "$ACR_PASSWORD" |
                            docker login "$REGISTRY" \
                                --username "$ACR_USER" \
                                --password-stdin

                        unset ACR_PASSWORD

                        docker push "$REGISTRY/smartcampus-backend:$IMAGE_TAG"
                        docker push "$REGISTRY/smartcampus-frontend:$IMAGE_TAG"

                        echo "Both images published with tag $IMAGE_TAG"
                    '''
                }
            }
        }

        // ==========================================
        // 10. GITOPS PROMOTION
        // ==========================================

        stage('Promote both images in GitOps') {
            steps {
                dir('promotion') {
                    deleteDir()

                    withCredentials([
                        gitUsernamePassword(
                            credentialsId: 'smartcampus-gitops',
                            gitToolName: 'Default'
                        )
                    ]) {
                        sh '''
                            set -eu
                            git clone --depth 1 --single-branch -b main "$GITOPS_URL" .
                        '''
                    }

                    sh '''
                        set -eu

                        awk -v tag="$IMAGE_TAG" '
                          $1 == "-" && $2 == "name:" { repo=$3 }

                          $1 == "newTag:" &&
                          (repo=="smartcampus-frontend" || repo=="smartcampus-backend") {
                            sub(/newTag:.*/, "newTag: " tag)
                            updated[repo]++
                          }

                          {print}

                          END {
                            if(updated["smartcampus-frontend"]!=1 ||
                               updated["smartcampus-backend"]!=1) exit 1
                          }
                        ' kustomization.yaml > release.tmp

                        mv release.tmp kustomization.yaml

                        kubectl kustomize . > rendered.tmp

                        for service in smartcampus-frontend smartcampus-backend; do
                            grep -F "image: $REGISTRY/$service:$IMAGE_TAG" rendered.tmp
                        done

                        rm rendered.tmp

                        git diff --check
                        git diff -- kustomization.yaml

                        git add -- kustomization.yaml

                        git -c user.name="SmartCampus Jenkins" \
                            -c user.email="jenkins@smartcampus.invalid" \
                            commit -m "Deploy $IMAGE_TAG"
                    '''

                    withCredentials([
                        gitUsernamePassword(
                            credentialsId: 'smartcampus-gitops',
                            gitToolName: 'Default'
                        )
                    ]) {
                        sh 'git push origin HEAD:main'
                    }
                }
            }
        }
    }

    // ==========================================
    // 11. ARCHIVE SECURITY REPORTS
    // ==========================================

    post {
        always {
            archiveArtifacts(
                artifacts: '*-report.json',
                allowEmptyArchive: true,
                fingerprint: true
            )

            echo 'SmartCampus CI/CD pipeline finished.'
        }

        success {
            echo 'SUCCESS: Security checks passed. Images published and GitOps updated.'
        }

        failure {
            echo 'FAILED: A test or security check blocked the delivery.'
        }
    }
}