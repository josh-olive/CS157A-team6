<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<%@ page import="java.sql.*" %>
<%!
    private String escapeHtml(String value) {
        if (value == null) return "";
        return value.replace("&", "&amp;")
                    .replace("<", "&lt;")
                    .replace(">", "&gt;")
                    .replace("\"", "&quot;")
                    .replace("'", "&#39;");
    }
%>
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <title>SproutScout - Our Suppliers</title>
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
            <form action="sproutscout-auth.jsp?action=login" method="post">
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

        <!-- Search Section -->
        <div class="search-section">
            <h1 class="title">Our Suppliers</h1>
            <p class="subtitle">Explore wholesale growers, distributors, and supply partners supporting SproutScout vendors.</p>
            <input
                type="text"
                id="searchSupplierInput"
                class="search-bar"
                placeholder="Search suppliers by name or email..."
                onkeyup="filterSuppliers()"
            />
        </div>

        <!-- Supplier Cards Grid Container -->
        <div class="vendor-grid-container">
            <h2 class="section-heading">All Registered Suppliers</h2>

            <ul class="vendor-grid" id="supplierList">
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
                        stmt = con.createStatement();

                        // Query Name and SupplierEmail columns from supplier table
                        rs = stmt.executeQuery("SELECT Name, SupplierEmail FROM sproutscout.supplier ORDER BY Name");

                        boolean hasResults = false;
                        while (rs.next()) {
                            hasResults = true;
                            String name = rs.getString("Name");
                            String supplierEmail = rs.getString("SupplierEmail");
                %>
                            <li class="vendor-card">
                                <a href="sproutscout-supplier-home.jsp?supplier=<%= java.net.URLEncoder.encode(supplierEmail, "UTF-8") %>" class="vendor-card-link">
                                <span class="vendor-type-badge">&#128278; Wholesale Supplier</span>
                                <h3 class="vendor-name"><%= escapeHtml(name) %></h3>
                                <div class="vendor-email">
                                    <strong>Contact:</strong> <%= escapeHtml(supplierEmail) %>
                                </div>
                                </a>
                            </li>
                <%
                        }

                        if (!hasResults) {
                            out.println("<li class='no-results'>No suppliers found in table 'supplier'.</li>");
                        }

                    } catch (Exception e) {
                        out.println("<div class='error-msg'>Database Connection Error: " + escapeHtml(e.getMessage()) + "</div>");
                    } finally {
                        if (rs != null) try { rs.close(); } catch (SQLException ignored) {}
                        if (stmt != null) try { stmt.close(); } catch (SQLException ignored) {}
                        if (con != null) try { con.close(); } catch (SQLException ignored) {}
                    }
                %>
            </ul>
        </div>

    </div>

    <footer class="footer">
        <p>&copy; 2026 SproutScout. Connecting communities with local farmers markets.</p>
    </footer>

    <!-- Login Box popup & Live Search Filtering Script -->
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

        function filterSuppliers() {
            var input = document.getElementById("searchSupplierInput");
            var filter = input.value.toLowerCase();
            var ul = document.getElementById("supplierList");
            if (!ul) return;

            var li = ul.getElementsByClassName("vendor-card");
            for (var i = 0; i < li.length; i++) {
                var nameEl = li[i].getElementsByClassName("vendor-name")[0];
                var emailEl = li[i].getElementsByClassName("vendor-email")[0];
                var textValue = ((nameEl ? (nameEl.textContent || nameEl.innerText) : "") + " " +
                                 (emailEl ? (emailEl.textContent || emailEl.innerText) : "")).toLowerCase();

                if (textValue.indexOf(filter) > -1) {
                    li[i].style.display = "";
                } else {
                    li[i].style.display = "none";
                }
            }
        }
    </script>

</body>
</html>
