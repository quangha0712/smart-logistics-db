package vn.smartlogistics.jobs;

import java.net.InetAddress;
import java.sql.CallableStatement;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.UUID;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;

public final class JobRunner {
    private final String jdbcUrl = env("DB_URL",
            "jdbc:sqlserver://localhost:14331;databaseName=LOGISTICS_CENTER;encrypt=true;trustServerCertificate=true");
    private final String username = env("DB_USER", "sa");
    private final String password = requiredEnv("DB_PASSWORD");
    private final String workerId = InetAddress.getLocalHost().getHostName() + "-" + UUID.randomUUID();
    private final long pollSeconds = Long.parseLong(env("JOB_POLL_SECONDS", "5"));

    private JobRunner() throws Exception { }

    public static void main(String[] args) throws Exception {
        JobRunner runner = new JobRunner();
        ScheduledExecutorService scheduler = Executors.newSingleThreadScheduledExecutor(r -> {
            Thread thread = new Thread(r, "sql-job-runner");
            thread.setDaemon(false);
            return thread;
        });
        Runtime.getRuntime().addShutdownHook(new Thread(scheduler::shutdown, "job-runner-shutdown"));
        System.out.printf("Job runner started as %s; polling every %d seconds.%n", runner.workerId, runner.pollSeconds);
        scheduler.scheduleWithFixedDelay(runner::pollSafely, 0, runner.pollSeconds, TimeUnit.SECONDS);
    }

    private void pollSafely() {
        try (Connection connection = open()) {
            try (CallableStatement enqueue = connection.prepareCall("{call dbo.usp_EnqueueDueJobs}")) {
                enqueue.execute();
            }
            while (true) {
                ClaimedJob job = claim(connection);
                if (job == null) return;
                execute(connection, job);
            }
        } catch (Exception e) {
            System.err.printf("[%s] Poll failed: %s%n", java.time.Instant.now(), e.getMessage());
        }
    }

    private ClaimedJob claim(Connection connection) throws SQLException {
        try (CallableStatement claim = connection.prepareCall("{call dbo.usp_ClaimNextJob(?)}")) {
            claim.setString(1, workerId);
            boolean hasResults = claim.execute();
            while (hasResults || claim.getUpdateCount() != -1) {
                if (hasResults) {
                    try (ResultSet rs = claim.getResultSet()) {
                        if (rs.next()) return new ClaimedJob(rs.getLong("JobQueueID"), rs.getString("JobCode"));
                    }
                }
                hasResults = claim.getMoreResults();
            }
            return null;
        }
    }

    private void execute(Connection connection, ClaimedJob job) {
        String procedure = switch (job.code()) {
            case "REFRESH_SNAPSHOT" -> "dbo.usp_RefreshShipmentSnapshot";
            case "SCAN_OVERDUE" -> "dbo.usp_ScanOverdueShipmentAlerts";
            default -> null;
        };
        try {
            if (procedure == null) throw new IllegalArgumentException("Unsupported JobCode: " + job.code());
            String note = callBusinessProcedure(connection, procedure);
            complete(connection, job.id(), note);
            System.out.printf("[%s] Job %d (%s) succeeded: %s%n", java.time.Instant.now(), job.id(), job.code(), note);
        } catch (Exception e) {
            try {
                fail(connection, job.id(), e.toString());
            } catch (SQLException markingFailure) {
                e.addSuppressed(markingFailure);
            }
            System.err.printf("[%s] Job %d (%s) failed: %s%n", java.time.Instant.now(), job.id(), job.code(), e.getMessage());
        }
    }

    private String callBusinessProcedure(Connection connection, String procedure) throws SQLException {
        try (CallableStatement call = connection.prepareCall("{call " + procedure + "}")) {
            boolean hasResults = call.execute();
            while (hasResults || call.getUpdateCount() != -1) {
                if (hasResults) {
                    try (ResultSet rs = call.getResultSet()) {
                        if (rs.next()) return rs.getString(1);
                    }
                }
                hasResults = call.getMoreResults();
            }
            return "completed";
        }
    }

    private void complete(Connection connection, long id, String result) throws SQLException {
        try (CallableStatement statement = connection.prepareCall("{call dbo.usp_CompleteJob(?,?,?)}")) {
            statement.setLong(1, id);
            statement.setString(2, workerId);
            statement.setString(3, result);
            statement.execute();
        }
    }

    private void fail(Connection connection, long id, String error) throws SQLException {
        try (CallableStatement statement = connection.prepareCall("{call dbo.usp_FailJob(?,?,?)}")) {
            statement.setLong(1, id);
            statement.setString(2, workerId);
            statement.setString(3, error.length() > 1000 ? error.substring(0, 1000) : error);
            statement.execute();
        }
    }

    private Connection open() throws SQLException {
        return DriverManager.getConnection(jdbcUrl, username, password);
    }

    private static String env(String key, String fallback) {
        String value = System.getenv(key);
        return value == null || value.isBlank() ? fallback : value;
    }

    private static String requiredEnv(String key) {
        String value = System.getenv(key);
        if (value == null || value.isBlank()) throw new IllegalStateException("Set environment variable " + key);
        return value;
    }

    private record ClaimedJob(long id, String code) { }
}
