<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<%@ page import="java.sql.*" %>
<%!
    private String escapeHtml(String value) {
        if (value == null) return "";
        return value.replace("&", "&amp;").replace("<", "&lt;")
                    .replace(">", "&gt;").replace("\"", "&quot;")
                    .replace("'", "&#39;");
    }
%>
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <title>SproutScout - Supplier Catalog</title>
    <link rel="stylesheet" href="styles.css">
    <style>
        .supplier-home { max-width: 1100px; margin: 30px auto; padding: 0 20px; }
        .supplier-banner, .supplier-product { background: #fff; border: 1px solid #dce5de; border-radius: 10px; padding: 20px; margin-bottom: 18px; }
        .supplier-product-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(240px, 1fr)); gap: 18px; }
        .supplier-product h3 { color: #2e6f40; margin-top: 0; }
        .supplier-product p { color: #4a5d4e; line-height: 1.45; }
        .supplier-meta { display: flex; flex-wrap: wrap; gap: 14px; color: #4a5d4e; font-size: .9rem; }
        .supplier-status { font-weight: bold; color: #2e6f40; }
    </style>
</head>
<body>
    <%@ include file="sproutscout-navbar.jsp" %>
    <div class="supplier-home">
        <%
            String supplierEmail = request.getParameter("supplier");
            String dbUrl = "jdbc:mysql://localhost:3306/sproutscout?autoReconnect=true&useSSL=false";
            String dbUser = "root";
            String dbPass = System.getenv("DB_PASSWORD");
            try {
                Class.forName("com.mysql.cj.jdbc.Driver");
                try (Connection con = DriverManager.getConnection(dbUrl, dbUser, dbPass)) {
                    try (Statement setup = con.createStatement()) {
                        setup.executeUpdate("CREATE TABLE IF NOT EXISTS sproutscout.supplier_catalog (" +
                            "SupplierEmail VARCHAR(255) NOT NULL, ProductID INT NOT NULL, SupplierDescription VARCHAR(1000), " +
                            "Price DECIMAL(10,2) NOT NULL DEFAULT 0.00, MinimumOrderQuantity INT NOT NULL DEFAULT 1, " +
                            "Quantity INT NOT NULL DEFAULT 0, RestockThreshold INT NOT NULL DEFAULT 0, " +
                            "Status VARCHAR(30) NOT NULL DEFAULT 'Available', PRIMARY KEY (SupplierEmail, ProductID))");
                    }

                    String supplierName = null;
                    String supplierSql = "SELECT Name FROM sproutscout.supplier WHERE SupplierEmail = ?";
                    try (PreparedStatement supplierStmt = con.prepareStatement(supplierSql)) {
                        supplierStmt.setString(1, supplierEmail);
                        try (ResultSet supplierRs = supplierStmt.executeQuery()) {
                            if (supplierRs.next()) supplierName = supplierRs.getString("Name");
                        }
                    }

                    if (supplierName == null) {
                        out.println("<div class='error-msg'>Supplier not found.</div>");
                    } else {
        %>
                        <a href="sproutscout-all-suppliers.jsp" class="back-btn">&larr; Back to All Suppliers</a>
                        <section class="supplier-banner">
                            <h1 class="title"><%= escapeHtml(supplierName) %></h1>
                            <p class="subtitle">Wholesale supplier catalog</p>
                            <p><strong>Contact:</strong> <%= escapeHtml(supplierEmail) %></p>
                        </section>

                        <h2 class="section-heading">Products Available to Vendors</h2>
                        <div class="supplier-product-grid">
                            <%
                                String catalogSql = "SELECT p.Name, c.SupplierDescription, c.Price, c.MinimumOrderQuantity, c.Quantity, c.Status " +
                                                    "FROM sproutscout.supplier_catalog c " +
                                                    "JOIN sproutscout.product p ON c.ProductID = p.ProductID " +
                                                    "WHERE c.SupplierEmail = ? ORDER BY p.Name";
                                try (PreparedStatement catalogStmt = con.prepareStatement(catalogSql)) {
                                    catalogStmt.setString(1, supplierEmail);
                                    try (ResultSet catalogRs = catalogStmt.executeQuery()) {
                                        boolean hasProducts = false;
                                        while (catalogRs.next()) {
                                            hasProducts = true;
                            %>
                                            <article class="supplier-product">
                                                <h3><%= escapeHtml(catalogRs.getString("Name")) %></h3>
                                                <p><%= escapeHtml(catalogRs.getString("SupplierDescription")) %></p>
                                                <div class="supplier-meta">
                                                    <span><strong>Price:</strong> $<%= String.format("%.2f", catalogRs.getDouble("Price")) %></span>
                                                    <span><strong>Minimum:</strong> <%= catalogRs.getInt("MinimumOrderQuantity") %></span>
                                                    <span><strong>Available:</strong> <%= catalogRs.getInt("Quantity") %></span>
                                                    <span class="supplier-status"><%= escapeHtml(catalogRs.getString("Status")) %></span>
                                                </div>
                                            </article>
                            <%
                                        }
                                        if (!hasProducts) out.println("<p class='no-results'>This supplier has not published a catalog yet.</p>");
                                    }
                                }
                            %>
                        </div>
        <%
                    }
                }
            } catch (Exception e) {
                out.println("<div class='error-msg'>Database Error: " + escapeHtml(e.getMessage()) + "</div>");
            }
        %>
    </div>
    <footer class="footer"><p>&copy; 2026 SproutScout. Connecting communities with local farmers markets.</p></footer>
</body>
</html>
