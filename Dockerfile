# Build stage: restore, compile and publish the app
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY app/src/ .
RUN dotnet publish App.csproj -c Release -o /out

# Runtime stage: the "chiseled" image has only what .NET needs (no shell, no package
# manager), so it has far fewer OS packages to patch. Runs as non-root.
FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble-chiseled
ENV PORT=8080
WORKDIR /srv
COPY --from=build /out .
USER $APP_UID
EXPOSE 8080
ENTRYPOINT ["dotnet", "App.dll"]
