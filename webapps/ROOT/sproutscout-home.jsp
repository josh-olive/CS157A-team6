<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<%@ page import="java.sql.*" %>
<%@ page import="java.util.HashMap" %>
<%@ page import="java.util.Map" %>
<%!
    private double getMarketAverageRating(Connection con, String eventId) throws SQLException {
        String sql = "SELECT v.UserEmail, r.Rating " +
                     "FROM sproutscout.attends a " +
                     "JOIN sproutscout.vendor v ON a.VendorName = v.Name " +
                     "JOIN sproutscout.writes w ON w.VendorEmail = v.UserEmail " +
                     "JOIN sproutscout.review r ON r.ReviewID = w.ReviewId " +
                     "WHERE a.EventID = ?";

        Map<String, Integer> vendorTotals = new HashMap<>();
        Map<String, Integer> vendorCounts = new HashMap<>();

        try (PreparedStatement stmt = con.prepareStatement(sql)) {
            stmt.setString(1, eventId);
            try (ResultSet rs = stmt.executeQuery()) {
                while (rs.next()) {
                    String vendorEmail = rs.getString("UserEmail");
                    vendorTotals.put(vendorEmail, vendorTotals.getOrDefault(vendorEmail, 0) + rs.getInt("Rating"));
                    vendorCounts.put(vendorEmail, vendorCounts.getOrDefault(vendorEmail, 0) + 1);
                }
            }
        }

        if (vendorTotals.isEmpty()) return 0.0;

        double totalVendorAverages = 0.0;
        for (String vendorEmail : vendorTotals.keySet()) {
            totalVendorAverages += (double) vendorTotals.get(vendorEmail) / vendorCounts.get(vendorEmail);
        }
        return totalVendorAverages / vendorTotals.size();
    }
%>
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <title>SproutScout - Discover Local Farmers Markets</title>
    <link rel="stylesheet" href="styles.css">
</head>
<body>

    <!-- Universal Navigation Bar -->
    <%@ include file="sproutscout-navbar.jsp" %>

    <!-- Pop-up Login Box -->
    <div id="loginModal" class="modal-overlay">
        <div class="login-modal-box">
            <span class="close-btn" onclick="closeLoginModal()">&times;</span>
            <h3>Account Login</h3>
            <form action="login" method="post">
                <select name="userType" required>
                    <option value="" disabled selected>Select user type...</option>
                    <option value="Customer">Customer</option>
                    <option value="Vendor">Vendor</option>
                    <option value="Supplier">Supplier</option>
                </select>
                <input type="email" name="email" placeholder="Email Address" required />
                <input type="password" name="password" placeholder="Password" required />
                <div class="btn-group">
                    <button type="submit" class="btn">Login</button>
                    <a href="sproutscout-register.jsp" class="btn btn-secondary">Create Account</a>
                </div>
            </form>
        </div>
    </div>

    <div class="main-content">
        
        <%
            String homeUserType = (String) session.getAttribute("userType");
            String homeUserEmail = (String) session.getAttribute("userEmail");
            boolean isLoggedIn = (homeUserEmail != null && !homeUserEmail.isEmpty());
        %>

        <!-- Title + Subtitle + Search Bar Section -->
        <div class="search-section">
            <% if (!isLoggedIn) { %>
                <h1 class="title">SproutScout</h1>
                <p class="subtitle">Discover fresh local produce, community farmers markets, and vendors near you.</p>
            <% } else if ("Vendor".equals(homeUserType)) { %>
                <h1 class="title">Vendor Portal</h1>
                <p class="subtitle">Manage your market attendance, coordinate with suppliers, and showcase your booth.</p>
            <% } else if ("Supplier".equals(homeUserType)) { %>
                <h1 class="title">Supplier Hub</h1>
                <p class="subtitle">Connect with active market vendors and manage wholesale distribution channels.</p>
            <% } else { %>
                <h1 class="title">Explore Local Markets</h1>
                <p class="subtitle">Welcome back! Browse upcoming farmers markets and support your favorite local vendors.</p>
            <% } %>

            <input 
                type="text" 
                id="searchInput" 
                class="search-bar" 
                placeholder="Search for available farmers markets..." 
                onkeyup="filterMarkets()"
            />
        </div>

        <!-- Markets Grid Container -->
        <div class="market-grid-container" id="marketsSection">
            <div class="section-header-row">
                <h2 class="section-heading">Available Farmers Markets</h2>
                <div class="market-filter-group">
                    <label for="dateFilterSelect" class="sr-only">Filter markets by date</label>
                    <select id="dateFilterSelect" class="market-filter-select" onchange="filterMarkets()">
                        <option value="all" selected>All Markets</option>
                        <option value="upcoming">Upcoming</option>
                        <option value="past">Past</option>
                    </select>
                </div>
            </div>

            <ul class="market-grid" id="marketList">
                <%
                    String dbUrl = "jdbc:mysql://localhost:3306/sproutscout?autoReconnect=true&useSSL=false";
                    String dbUser = "root";
                    String dbPass = System.getenv("DB_PASSWORD");

                    Connection con = null;
                    Statement stmt = null;
                    ResultSet rs = null;

                    try {
                        Class.forName("com.mysql.cj.jdbc.Driver");
                        con = DriverManager.getConnection(dbUrl, dbUser, dbPass);

                        boolean isVendor = "Vendor".equals(homeUserType);
                        String currentVendorName = null;

                        if (isVendor && homeUserEmail != null) {
                            String vNameQuery = "SELECT Name FROM sproutscout.vendor WHERE UserEmail = ?";
                            try (PreparedStatement vpst = con.prepareStatement(vNameQuery)) {
                                vpst.setString(1, homeUserEmail);
                                try (ResultSet vrs = vpst.executeQuery()) {
                                    if (vrs.next()) {
                                        currentVendorName = vrs.getString("Name");
                                    }
                                }
                            }
                        }

                        if ("POST".equalsIgnoreCase(request.getMethod()) && isVendor && currentVendorName != null) {
                            String action = request.getParameter("action");
                            String eventIdParam = request.getParameter("eventId");
                            if (eventIdParam != null && !eventIdParam.trim().isEmpty()) {
                                int targetEventId = Integer.parseInt(eventIdParam);
                                if ("attendMarket".equals(action)) {
                                    String checkAttendSql = "SELECT 1 FROM sproutscout.attends WHERE EventID = ? AND VendorName = ?";
                                    boolean alreadyAttending = false;
                                    try (PreparedStatement checkStmt = con.prepareStatement(checkAttendSql)) {
                                        checkStmt.setInt(1, targetEventId);
                                        checkStmt.setString(2, currentVendorName);
                                        try (ResultSet checkRs = checkStmt.executeQuery()) {
                                            alreadyAttending = checkRs.next();
                                        }
                                    }
                                    if (!alreadyAttending) {
                                        // Mark vendor market attendance
                                        String insertAttendSql = "INSERT INTO sproutscout.attends (EventID, VendorName) VALUES (?, ?)";
                                        try (PreparedStatement insertStmt = con.prepareStatement(insertAttendSql)) {
                                            insertStmt.setInt(1, targetEventId);
                                            insertStmt.setString(2, currentVendorName);
                                            insertStmt.executeUpdate();
                                        }
                                    }
                                    response.sendRedirect("sproutscout-home.jsp");
                                    return;
                                } else if ("cancelAttendance".equals(action)) {
                                    // Cancel vendor market attendance
                                    String deleteAttendSql = "DELETE FROM sproutscout.attends WHERE EventID = ? AND VendorName = ?";
                                    try (PreparedStatement deleteStmt = con.prepareStatement(deleteAttendSql)) {
                                        deleteStmt.setInt(1, targetEventId);
                                        deleteStmt.setString(2, currentVendorName);
                                        deleteStmt.executeUpdate();
                                    }
                                    response.sendRedirect("sproutscout-home.jsp");
                                    return;
                                }
                            }
                        }

                        stmt = con.createStatement();

                        rs = stmt.executeQuery("SELECT EventId, Name, Address, `Date/Time` FROM sproutscout.event");

                        boolean hasResults = false;
                        
                        while(rs.next()) {
                            hasResults = true;
                            int eventId = rs.getInt("EventId");
                            String name = rs.getString("Name");
                            String address = rs.getString("Address");
                            String dateTime = rs.getString("Date/Time");
                            double marketAverageRating = getMarketAverageRating(con, String.valueOf(eventId));

                            long eventEpochMs = 0L;
                            boolean hasValidDate = false;
                            try {
                                Timestamp ts = rs.getTimestamp("Date/Time");
                                if (ts != null) {
                                    eventEpochMs = ts.getTime();
                                    hasValidDate = true;
                                }
                            } catch (Exception ignored) {}

                            boolean isAttending = false;
                            if (isVendor && currentVendorName != null) {
                                String checkAttendSql = "SELECT 1 FROM sproutscout.attends WHERE EventID = ? AND VendorName = ?";
                                try (PreparedStatement cpst = con.prepareStatement(checkAttendSql)) {
                                    cpst.setInt(1, eventId);
                                    cpst.setString(2, currentVendorName);
                                    try (ResultSet crs = cpst.executeQuery()) {
                                        if (crs.next()) {
                                            isAttending = true;
                                        }
                                    }
                                }
                            }
                %>
                            <li class="market-card <%= (isVendor && isAttending) ? "attending-market-card" : "" %>" data-event-time="<%= hasValidDate ? eventEpochMs : "" %>">
                                <div class="market-link">
                                    <div class="card-header">
                                        <h3 class="market-name">
                                            <a href="sproutscout-vendors.jsp?id=<%= eventId %>" style="text-decoration: none; color: inherit;">
                                                <%= name %>
                                            </a>  
                                        </h3>
                                        <span class="market-rating">&#9733; <%= String.format("%.1f", marketAverageRating) %></span>
                                    </div>
                                    <p class="market-address">
                                        <strong>Location:</strong> <%= (address != null && !address.trim().isEmpty() ? address : "Address unavailable") %>
                                    </p>

                                    <div class="date-attendance">
                                    <% if (dateTime != null && !dateTime.trim().isEmpty()) { %>
                                        <div class="market-meta">
                                            <strong>Date/Time:</strong> <%= dateTime %>
                                        </div>
                                    <% } %>
                            
                                    <% if ("Vendor".equals(homeUserType)) { %>
                                        <% if (isAttending) { %>
                                            <div class="attending-hover-box">
                                                <span class="attending-badge">✓ Attending</span>
                                                <form action="sproutscout-home.jsp" method="post" class="cancel-attend-form">
                                                    <input type="hidden" name="action" value="cancelAttendance" />
                                                    <input type="hidden" name="eventId" value="<%= eventId %>" />
                                                    <button type="submit" class="btn-cancel-attend">Cancel Attendance</button>
                                                </form>
                                            </div>
                                        <% } else { %>
                                            <form action="sproutscout-home.jsp" method="post" class="attend-form">
                                                <input type="hidden" name="action" value="attendMarket" />
                                                <input type="hidden" name="eventId" value="<%= eventId %>" />
                                                <button type="submit" class="btn-attend-inline">Attend Market</button>
                                            </form>
                                        <% } %>
                                    <% } else if ("Supplier".equals(homeUserType)) { %>
                                        <span style="font-size: 0.8rem; color: #1a4329; font-weight: 600;">View Supplier Logistics</span>
                                    <% } else if ("Customer".equals(homeUserType)) { %>
                                        <span style="font-size: 0.8rem; color: #1a4329; font-weight: 600;">Open to Public</span>
                                    <% } %>
                                    </div>
                                </div>
                            </li>
                <%
                        }

                        if (!hasResults) {
                            out.println("<li class='no-results'>No events found in table 'event'.</li>");
                        }

                    } catch(Exception e) {
                        out.println("<div class='error-msg'>Database Connection Error: " + e.getMessage() + "</div>");
                    } finally {
                        if (rs != null) try { rs.close(); } catch(SQLException ignored) {}
                        if (stmt != null) try { stmt.close(); } catch(SQLException ignored) {}
                        if (con != null) try { con.close(); } catch(SQLException ignored) {}
                    }
                %>
            </ul>
        </div>

    </div>

    <footer class="footer">
        <p>&copy; 2026 SproutScout. Connecting communities with local farmers markets.</p>
    </footer>

    <!-- Login Box popup & Live Market Search Script & Market Filtering -->
    <script>
        function openLoginModal() {
            document.getElementById('loginModal').style.display = 'flex';
        }

        function closeLoginModal() {
            document.getElementById('loginModal').style.display = 'none';
        }

        window.onclick = function(event) {
            var modal = document.getElementById('loginModal');
            if (event.target == modal) {
                modal.style.display = 'none';
            }
        }

        function filterMarkets() {
            var input = document.getElementById("searchInput");
            var filter = input.value.toLowerCase();
            var dateFilter = document.getElementById("dateFilterSelect").value;
            var ul = document.getElementById("marketList");
            var li = ul.getElementsByClassName("market-card");
            var now = Date.now();

            for (var i = 0; i < li.length; i++) {
                var nameEl = li[i].getElementsByClassName("market-name")[0];
                var addrEl = li[i].getElementsByClassName("market-address")[0];
                var textValue = (nameEl.textContent || nameEl.innerText) + " " + (addrEl.textContent || addrEl.innerText);
                var matchesText = textValue.toLowerCase().indexOf(filter) > -1;

                var rawTime = li[i].getAttribute("data-event-time");
                var matchesDate = true;

                if (dateFilter === "upcoming") {
                    matchesDate = rawTime !== "" && Number(rawTime) >= now;
                } else if (dateFilter === "past") {
                    matchesDate = rawTime !== "" && Number(rawTime) < now;
                }

                if (matchesText && matchesDate) {
                    li[i].style.display = "";
                } else {
                    li[i].style.display = "none";
                }
            }
        }
    </script>

</body>
</html>
