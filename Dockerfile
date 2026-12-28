FROM eclipse-temurin:21-jre
WORKDIR /app
COPY target/results.jar app.jar
USER 10001
ENV JAVA_TOOL_OPTIONS="-Xms64m -Xmx240m -XX:ActiveProcessorCount=2"
EXPOSE 8080
ENTRYPOINT ["java","-jar","app.jar"]
