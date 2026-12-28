pipeline {
  agent any
  options { disableConcurrentBuilds(); timeout(time: 25, unit: 'MINUTES') }
  parameters { booleanParam(name: 'DEPLOY', defaultValue: false, description: 'Deploy to local CloudScale only') }
  stages {
    stage('Verify') {
      steps { sh 'mvn -B clean verify' }
      post { always { junit allowEmptyResults: true, testResults: 'target/surefire-reports/*.xml' } }
    }
    stage('Build') {
      steps {
        script { env.IMAGE = "cloudscale:" + sh(script: 'git rev-parse --short=12 HEAD',returnStdout:true).trim() + "-" + env.BUILD_NUMBER }
        sh 'docker build -t "$IMAGE" .'
      }
    }
    stage('Release locally') {
      when { expression { params.DEPLOY } }
      steps {
        sh '''
          set -eu
          k() { kubectl --context cloudscale -n cloudscale "$@"; }
          k get deployment api
          minikube -p cloudscale image load "$IMAGE"
          k set image deployment/api api="$IMAGE"
          if ! k rollout status deployment/api --timeout=300s; then
            k rollout undo deployment/api
            k rollout status deployment/api --timeout=300s
            exit 1
          fi
          k get deployment api -o jsonpath='{.spec.template.spec.containers[0].image}'
        '''
      }
    }
  }
}
