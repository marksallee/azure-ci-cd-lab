# Build stage: restore, compile and publish the app
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY app/src/ .
RUN dotnet publish App.csproj -c Release -o /out

# Runtime stage: only the runtime and the published app, running as non-root
FROM mcr.microsoft.com/dotnet/aspnet:10.0
ENV PORT=8080
WORKDIR /srv
COPY --from=build /out .
USER $APP_UID
EXPOSE 8080
ENTRYPOINT ["dotnet", "App.dll"]
