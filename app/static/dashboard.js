const byId = id => document.getElementById(id);

function formatUptime(total) {
    const days = Math.floor(total / 86400);
    const hours = Math.floor((total % 86400) / 3600);
    const minutes = Math.floor((total % 3600) / 60);
    const seconds = total % 60;
    return `${days}d ${hours}h ${minutes}m ${seconds}s`;
}

function updateClock() {
    byId("clock").textContent = new Intl.DateTimeFormat(undefined, {
        hour: "2-digit", minute: "2-digit", second: "2-digit",
        hour12: false
    }).format(new Date());
}

async function refreshDashboard() {
    const button = byId("refresh");
    button.classList.add("loading");

    try {
        const [statusResponse, healthResponse] = await Promise.all([
            fetch("/api/status", { cache: "no-store" }),
            fetch("/health", { cache: "no-store" })
        ]);

        if (!statusResponse.ok || !healthResponse.ok) {
            throw new Error("Application health check failed");
        }

        const data = await statusResponse.json();
        const health = await healthResponse.json();
        const online = data.status === "online" && health.status === "healthy";

        byId("app-status").textContent = online ? "OPERATIONAL" : "DEGRADED";
        byId("app-status").style.color = online ? "var(--green)" : "#e17a69";
        byId("app-dot").style.background = online ? "var(--green)" : "#e17a69";
        byId("app-detail").textContent = online ? "Health endpoint responding" : "Health check requires attention";
        byId("flask-state").textContent = online ? "ONLINE" : "OFFLINE";
        byId("flask-state").style.color = online ? "var(--green)" : "#e17a69";
        byId("uptime").textContent = formatUptime(data.uptime_seconds);
        byId("version").textContent = data.version;
        byId("environment").textContent = data.environment.toUpperCase();
        byId("side-version").textContent = data.version;
    } catch (error) {
        byId("app-status").textContent = "OFFLINE";
        byId("app-status").style.color = "#e17a69";
        byId("app-dot").style.background = "#e17a69";
        byId("app-detail").textContent = "Unable to reach application";
        byId("flask-state").textContent = "OFFLINE";
        byId("flask-state").style.color = "#e17a69";
    } finally {
        button.classList.remove("loading");
    }
}

updateClock();
refreshDashboard();
setInterval(updateClock, 1000);
setInterval(refreshDashboard, 10000);
byId("refresh").addEventListener("click", refreshDashboard);
byId("footer-year").textContent = new Date().getFullYear();
