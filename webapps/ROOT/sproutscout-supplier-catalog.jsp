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
        .catalog-container { max-width: 1150px; margin: 24px auto; padding: 0 20px; }
        .catalog-card { background: #fff; border: 1px solid #dce5de; border-radius: 10px; padding: 20px; margin-bottom: 24px; }
        .catalog-form { display: grid; grid-template-columns: repeat(auto-fit, minmax(180px, 1fr)); gap: 12px; align-items: end; }
        .catalog-form label { display: flex; flex-direction: column; gap: 5px; color: #1a4329; font-weight: 600; font-size: .9rem; }
        .catalog-form input, .catalog-form textarea, .catalog-form select { padding: 8px 10px; border: 1px solid #cbd5ce; border-radius: 6px; font: inherit; font-weight: normal; }
        .catalog-form textarea { min-height: 70px; resize: vertical; }
        .catalog-wide { grid-column: 1 / -1; }
        .catalog-table { width: 100%; border-collapse: collapse; background: #fff; }
        .catalog-table th, .catalog-table td { padding: 9px; border-bottom: 1px solid #e6ece7; text-align: left; vertical-align: top; }
        .catalog-table th { background: #f2f6f3; color: #1a4329; }
        .catalog-table input, .catalog-table select { width: 100%; box-sizing: border-box; padding: 6px; border: 1px solid #cbd5ce; border-radius: 5px; }
        .catalog-actions { display: flex; gap: 6px; }
        .catalog-actions button { border: 0; border-radius: 5px; padding: 7px 9px; cursor: pointer; }
        .catalog-actions .save { background: #2e6f40; color: #fff; }
        .catalog-actions .delete { background: #fadbd8; color: #8a1c13; }
    </style>
</head>
<body>
    <%@ include file="sproutscout-navbar.jsp" %>
    <div class="catalog-container">
        <%
            String supplierEmail = (String) session.getAttribute("userEmail");
            String role = (String) session.getAttribute("userType");
            if (supplierEmail == null || !"Supplier".equals(role)) {
                response.sendRedirect("sproutscout-home.jsp?error=unauthorized");
                return;
            }

            String dbUrl = "jdbc:mysql://localhost:3306/sproutscout?autoReconnect=true&useSSL=false";
            String dbUser = "root";
            String dbPass = System.getenv("DB_PASSWORD");
            String message = null;
            String error = null;

            Class.forName("com.mysql.cj.jdbc.Driver");
            try (Connection con = DriverManager.getConnection(dbUrl, dbUser, dbPass)) {
                String action = request.getParameter("action");

                if ("saveCatalog".equals(action) && "POST".equalsIgnoreCase(request.getMethod())) {
                    String productName = request.getParameter("productName");
                    String description = request.getParameter("description");
                    double price = Double.parseDouble(request.getParameter("price"));
                    int quantity = Integer.parseInt(request.getParameter("quantity"));

                    if (productName == null || productName.trim().isEmpty() || price < 0 || quantity < 0) {
                        error = "Enter valid product, price, and quantity values.";
                    } else {
                        int productId = 0;
                        String findProductSql = "SELECT ProductID FROM sproutscout.product WHERE Name = ?";
                        try (PreparedStatement findProduct = con.prepareStatement(findProductSql)) {
                            findProduct.setString(1, productName.trim());
                            try (ResultSet productRs = findProduct.executeQuery()) {
                                if (productRs.next()) productId = productRs.getInt("ProductID");
                            }
                        }

                        if (productId == 0) {
                            String maxIdSql = "SELECT MAX(ProductID) FROM sproutscout.product";
                            int maxProductId = 0;
                            try (PreparedStatement maxStmt = con.prepareStatement(maxIdSql);
                                 ResultSet maxRs = maxStmt.executeQuery()) {
                                if (maxRs.next() && !maxRs.wasNull()) maxProductId = maxRs.getInt(1);
                            }
                            productId = maxProductId + 1;
                            String productSql = "INSERT INTO sproutscout.product (ProductID, Name, Description) VALUES (?, ?, ?)";
                            try (PreparedStatement productStmt = con.prepareStatement(productSql)) {
                                productStmt.setInt(1, productId);
                                productStmt.setString(2, productName.trim());
                                productStmt.setString(3, description);
                                productStmt.executeUpdate();
                            }
                        } else {
                            String updateProductSql = "UPDATE sproutscout.product SET Description = ? WHERE ProductID = ?";
                            try (PreparedStatement updateProduct = con.prepareStatement(updateProductSql)) {
                                updateProduct.setString(1, description);
                                updateProduct.setInt(2, productId);
                                updateProduct.executeUpdate();
                            }
                        }

                        int inventoryId = 0;
                        String inventorySql = "SELECT InventoryId FROM sproutscout.supplier WHERE SupplierEmail = ?";
                        try (PreparedStatement inventoryStmt = con.prepareStatement(inventorySql)) {
                            inventoryStmt.setString(1, supplierEmail);
                            try (ResultSet inventoryRs = inventoryStmt.executeQuery()) {
                                if (inventoryRs.next()) inventoryId = inventoryRs.getInt("InventoryId");
                            }
                        }
                        if (inventoryId == 0) {
                            error = "This supplier does not have an inventory assigned.";
                        } else {
                            String updateStockSql = "UPDATE sproutscout.stock SET Price = ?, Quantity = ? " +
                                                    "WHERE InventoryId = ? AND ProductId = ?";
                            int rowsUpdated;
                            try (PreparedStatement updateStock = con.prepareStatement(updateStockSql)) {
                                updateStock.setDouble(1, price);
                                updateStock.setInt(2, quantity);
                                updateStock.setInt(3, inventoryId);
                                updateStock.setInt(4, productId);
                                rowsUpdated = updateStock.executeUpdate();
                            }

                            if (rowsUpdated == 0) {
                                String insertStockSql = "INSERT INTO sproutscout.stock " +
                                                        "(InventoryId, ProductId, Price, Quantity) VALUES (?, ?, ?, ?)";
                                try (PreparedStatement insertStock = con.prepareStatement(insertStockSql)) {
                                    insertStock.setInt(1, inventoryId);
                                    insertStock.setInt(2, productId);
                                    insertStock.setDouble(3, price);
                                    insertStock.setInt(4, quantity);
                                    insertStock.executeUpdate();
                                }
                            }
                            try (PreparedStatement lastUpdated = con.prepareStatement("UPDATE sproutscout.inventory SET LastUpdated = CURDATE() WHERE InventoryId = ?")) {
                                lastUpdated.setInt(1, inventoryId);
                                lastUpdated.executeUpdate();
                            }
                            message = "Catalog and inventory updated.";
                        }
                    }
                } else if ("deleteCatalog".equals(action) && "POST".equalsIgnoreCase(request.getMethod())) {
                    int productId = Integer.parseInt(request.getParameter("productId"));
                    String deleteSql = "DELETE st FROM sproutscout.stock st JOIN sproutscout.supplier s ON st.InventoryId = s.InventoryId WHERE s.SupplierEmail = ? AND st.ProductID = ?";
                    try (PreparedStatement deleteStmt = con.prepareStatement(deleteSql)) {
                        deleteStmt.setString(1, supplierEmail);
                        deleteStmt.setInt(2, productId);
                        deleteStmt.executeUpdate();
                    }
                    message = "Product removed from your wholesale catalog.";
                }
        %>
        <h1 class="title">Wholesale Catalog Management</h1>
        <p class="subtitle">Manage the products, prices, descriptions, and inventory available to vendors.</p>

        <% if (message != null) { %><div class="banner-msg"><%= escapeHtml(message) %></div><% } %>
        <% if (error != null) { %><div class="banner-err"><%= escapeHtml(error) %></div><% } %>

        <div class="catalog-card">
            <h2>Add or Update Wholesale Product</h2>
            <form class="catalog-form" action="sproutscout-supplier-catalog.jsp" method="post">
                <input type="hidden" name="action" value="saveCatalog">
                <label>Product name<input name="productName" required></label>
                <label>Wholesale price<input type="number" name="price" min="0" step="0.01" required></label>
                <label>Current quantity<input type="number" name="quantity" min="0" value="0" required></label>
                <label class="catalog-wide">Product specifications/details<textarea name="description" required></textarea></label>
                <button class="btn" type="submit">Save Catalog Product</button>
            </form>
        </div>

        <div class="catalog-card">
            <h2>Inventory Tracking</h2>
            <table class="catalog-table">
                <thead><tr><th>Product</th><th>Details</th><th>Price</th><th>Quantity</th><th>Action</th></tr></thead>
                <tbody>
                <%
                    String listSql = "SELECT p.ProductID, p.Name, p.Description, st.Price, st.Quantity " +
                                     "FROM sproutscout.supplier s JOIN sproutscout.inventory i ON s.InventoryId = i.InventoryId " +
                                     "JOIN sproutscout.stock st ON i.InventoryId = st.InventoryId " +
                                     "JOIN sproutscout.product p ON st.ProductID = p.ProductID " +
                                     "WHERE s.SupplierEmail = ? ORDER BY p.Name";
                    try (PreparedStatement listStmt = con.prepareStatement(listSql)) {
                        listStmt.setString(1, supplierEmail);
                        try (ResultSet catalogRs = listStmt.executeQuery()) {
                            boolean hasRows = false;
                            while (catalogRs.next()) {
                                hasRows = true;
                %>
                            <tr>
                                <form action="sproutscout-supplier-catalog.jsp" method="post">
                                <input type="hidden" name="action" value="saveCatalog">
                                <td><input name="productName" value="<%= escapeHtml(catalogRs.getString("Name")) %>" required></td>
                                <td><textarea name="description" required><%= escapeHtml(catalogRs.getString("Description")) %></textarea></td>
                                <td><input type="number" name="price" min="0" step="0.01" value="<%= catalogRs.getDouble("Price") %>" required></td>
                                <td><input type="number" name="quantity" min="0" value="<%= catalogRs.getInt("Quantity") %>" required></td>
                                <td class="catalog-actions"><button class="save" type="submit">Save</button></td>
                                </form>
                            </tr>
                            <tr><td colspan="5"><form action="sproutscout-supplier-catalog.jsp" method="post"><input type="hidden" name="action" value="deleteCatalog"><input type="hidden" name="productId" value="<%= catalogRs.getInt("ProductID") %>"><button class="delete" type="submit">Remove <%= escapeHtml(catalogRs.getString("Name")) %></button></form></td></tr>
                <%
                            }
                            if (!hasRows) {
                %>
                            <tr><td colspan="5">No catalog products yet.</td></tr>
                <%
                            }
                        }
                    }
                %>
                </tbody>
            </table>
        </div>
        <%
            } catch (Exception e) {
                out.println("<div class='banner-err'>Catalog error: " + escapeHtml(e.getMessage()) + "</div>");
            }
        %>
    </div>
    <footer class="footer"><p>&copy; 2026 SproutScout. Connecting communities with local farmers markets.</p></footer>
</body>
</html>
