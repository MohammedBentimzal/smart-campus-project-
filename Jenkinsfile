pipeline {
    agent any
    options {
        skipDefaultCheckout(true)
        disableConcurrentBuilds()
        timeout(time: 40, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }
    triggers { githubPush() }
    environment {
        REGISTRY = 'acrsmartcampusd3d4e2835487.azurecr.io'
        GITOPS_URL = 'https://github.com/MohammedBentimzal/smartcampus-gitops.git'
        CI = 'true'
        NEXT_TELEMETRY_DISABLED = '1'
    }
    stages {
        stage('Checkout main') {
            steps {
                deleteDir()
                checkout scm
                script {
                    def sha = sh(script: 'git rev-parse --short=12 HEAD', returnStdout: true).trim()
                    env.IMAGE_TAG = "build-${env.BUILD_NUMBER}-${sha}"
                    currentBuild.displayName = env.IMAGE_TAG
                }
                sh '''
                    set -eu
                    git log -1 --oneline
                    test "$(git rev-parse HEAD)" = "$(git rev-parse refs/remotes/origin/main)"
                    docker version
                    kubectl version --client
                    test -f frontend/.dockerignore
                    test -f backend/.dockerignore
                    if grep -q smartcampus-build.tar.gz backend/Dockerfile; then
                        echo "Commit the standalone backend Dockerfile to main first."
                        exit 1
                    fi
                '''
            }
        }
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
        stage('Build app images') {
            steps {
                sh '''
                    set -eu
                    docker build --build-arg API_URL=http://api:8080 -t "$REGISTRY/smartcampus-frontend:$IMAGE_TAG" ./frontend
                    docker build -t "$REGISTRY/smartcampus-backend:$IMAGE_TAG" ./backend
                '''
            }
        }
        stage('Check Next.js API destination') {
            steps {
                sh '''
                    set -eu
                    docker run --rm --network none --entrypoint node "$REGISTRY/smartcampus-frontend:$IMAGE_TAG" -e '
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
        stage('Publish both images to ACR') {
            steps {
                withCredentials([usernamePassword(credentialsId: 'smartcampus-acr', usernameVariable: 'ACR_USER', passwordVariable: 'ACR_PASSWORD')]) {
                    sh '''
                        set +x
                        set -eu
                        umask 077
                        DOCKER_CONFIG=$(mktemp -d)
                        export DOCKER_CONFIG
                        trap 'rm -rf "$DOCKER_CONFIG"' EXIT
                        printf '%s' "$ACR_PASSWORD" | docker login "$REGISTRY" --username "$ACR_USER" --password-stdin
                        unset ACR_PASSWORD
                        docker push "$REGISTRY/smartcampus-backend:$IMAGE_TAG"
                        docker push "$REGISTRY/smartcampus-frontend:$IMAGE_TAG"
                        echo "Both images published with tag $IMAGE_TAG"
                    '''
                }
            }
        }
        stage('Promote both images in GitOps') {
            steps {
                dir('promotion') {
                    deleteDir()
                    withCredentials([gitUsernamePassword(credentialsId: 'smartcampus-gitops', gitToolName: 'Default')]) {
                        sh '''
                            set -eu
                            git clone --depth 1 --single-branch -b main "$GITOPS_URL" .
                        '''
                    }
                    sh '''
                        set -eu
                        # Only the two application tags are promoted. Refuse unfamiliar layouts.
                        awk -v tag="$IMAGE_TAG" '
                          $1 == "-" && $2 == "name:" { repo=$3 }
                          $1 == "newTag:" && (repo=="smartcampus-frontend" || repo=="smartcampus-backend") {
                            sub(/newTag:.*/, "newTag: " tag); updated[repo]++
                          }
                          {print}
                          END { if(updated["smartcampus-frontend"]!=1 || updated["smartcampus-backend"]!=1) exit 1 }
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
                        git -c user.name="SmartCampus Jenkins" -c user.email="jenkins@smartcampus.invalid" commit -m "Deploy $IMAGE_TAG"
                    '''
                    withCredentials([gitUsernamePassword(credentialsId: 'smartcampus-gitops', gitToolName: 'Default')]) {
                        sh 'git push origin HEAD:main'
                    }
                }
            }
        }
    }
}
