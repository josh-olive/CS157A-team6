<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<%@ page import="java.sql.*" %>
<%@ page import="java.util.ArrayList" %>
<%@ page import="java.util.List" %>
<%!
    private String escapeHtml(String value) {
        if (value == null) return "";
        return value.replace("&", "&amp;")
                    .replace("<", "&lt;")
                    .replace(">", "&gt;")
                    .replace("\"", "&quot;")
                    .replace("'", "&#39;");
    }

    private static class StorefrontProduct {
        int productId;
        String name;
        String description;
        double price;
        int quantity;
    }
%>
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <title>SproutScout - Storefront Management</title>
    <link rel="stylesheet" href="styles.css">
    <style>
        
    </style>
</head>
<body>

    <!-- Universal Navigation Bar -->
    <%@ include file="sproutscout-navbar.jsp" %>

    <div class="main-content">
        <%
            String currentUserEmail = (String) session.getAttribute("userEmail");
            String currentUserType = (String) session.getAttribute("userType");
            boolean isLoggedIn = (currentUserEmail != null && !currentUserEmail.trim().isEmpty());

            String dbUrl = "jdbc:mysql://localhost:3306/sproutscout?autoReconnect=true&useSSL=false";
            String dbUser = "root";
            String dbPass = System.getenv("DB_PASSWORD");

            String statusMessage = null;
            boolean statusSuccess = false;
            String selectedProductIdParam = request.getParameter("productId");
            String modeParam = request.getParameter("mode");

            String[] availableVendorTypes = {
                "Fresh Produce",
                "Hot Food & Eats",
                "Handmade & Crafts",
                "Bakery & Sweets"
            };

            if (!isLoggedIn || !"Vendor".equals(currentUserType)) {
        %>
                <div class="error-msg">
                    Storefront management is only available to logged-in <strong>Vendor</strong> accounts.
                </div>
                <a href="sproutscout-home.jsp" class="back-btn">&larr; Back to Markets</a>
        <%
            } else {
                Connection con = null;
                try {
                    Class.forName("com.mysql.cj.jdbc.Driver");
                    con = DriverManager.getConnection(dbUrl, dbUser, dbPass);

                    String vendorName = null;
                    String vendorType = null;
                    String vendorDescription = null;
                    String inventoryId = null;

                    String loadVendorSql = "SELECT Name, Type, Description, InventoryId FROM sproutscout.vendor WHERE UserEmail = ?";
                    try (PreparedStatement vStmt = con.prepareStatement(loadVendorSql)) {
                        vStmt.setString(1, currentUserEmail);
                        try (ResultSet vRs = vStmt.executeQuery()) {
                            if (vRs.next()) {
                                vendorName = vRs.getString("Name");
                                vendorType = vRs.getString("Type");
                                vendorDescription = vRs.getString("Description");
                                inventoryId = vRs.getString("InventoryId");
                            }
                        }
                    }

                    if (vendorName == null) {
        %>
                        <div class="error-msg">No vendor profile found for <strong><%= escapeHtml(currentUserEmail) %></strong>.</div>
        <%
                    } else {
                        // Handle add/remove POST actions for Vendor details and Product
                        if ("POST".equalsIgnoreCase(request.getMethod())) {
                            String action = request.getParameter("action");

                            if ("updateVendor".equals(action)) {
                                String newVendorName = request.getParameter("vendorName");
                                String newVendorType = request.getParameter("vendorType");
                                String newVendorDescription = request.getParameter("vendorDescription");

                                if (newVendorName == null || newVendorName.trim().isEmpty()) {
                                    statusMessage = "Vendor name cannot be empty.";
                                } else {
                                    con.setAutoCommit(false);
                                    try {
                                        // Update vendor details in the vendor table
                                        String updVendorSql = "UPDATE sproutscout.vendor SET Name = ?, Type = ?, Description = ? WHERE UserEmail = ?";
                                        try (PreparedStatement updStmt = con.prepareStatement(updVendorSql)) {
                                            updStmt.setString(1, newVendorName.trim());
                                            updStmt.setString(2, (newVendorType != null && !newVendorType.trim().isEmpty()) ? newVendorType.trim() : null);
                                            updStmt.setString(3, (newVendorDescription != null && !newVendorDescription.trim().isEmpty()) ? newVendorDescription.trim() : null);
                                            updStmt.setString(4, currentUserEmail);
                                            updStmt.executeUpdate();
                                        }

                                        if (!newVendorName.trim().equals(vendorName)) {
                                            String updAttendsSql = "UPDATE sproutscout.attends SET VendorName = ? WHERE VendorName = ?";
                                            try (PreparedStatement attStmt = con.prepareStatement(updAttendsSql)) {
                                                attStmt.setString(1, newVendorName.trim());
                                                attStmt.setString(2, vendorName);
                                                attStmt.executeUpdate();
                                            }
                                        }

                                        con.commit();
                                        vendorName = newVendorName.trim();
                                        vendorType = (newVendorType != null && !newVendorType.trim().isEmpty()) ? newVendorType.trim() : null;
                                        vendorDescription = (newVendorDescription != null && !newVendorDescription.trim().isEmpty()) ? newVendorDescription.trim() : null;
                                        statusSuccess = true;
                                        statusMessage = "Vendor details updated.";
                                    } catch (Exception ex) {
                                        try { con.rollback(); } catch (SQLException ignored) {}
                                        statusMessage = "Error updating vendor details: " + ex.getMessage();
                                    } finally {
                                        try { con.setAutoCommit(true); } catch (SQLException ignored) {}
                                    }
                                }

                            } else if ("addProduct".equals(action)) {
                                String pName = request.getParameter("productName");
                                String pDesc = request.getParameter("productDescription");
                                String pPriceStr = request.getParameter("productPrice");
                                String pQtyStr = request.getParameter("productQuantity");

                                try {
                                    double pPrice = Double.parseDouble(pPriceStr);
                                    int pQty = Integer.parseInt(pQtyStr);

                                    if (pName == null || pName.trim().isEmpty()) {
                                        statusMessage = "Product name is required.";
                                    } else if (pPrice < 0 || pQty < 0) {
                                        statusMessage = "Price and quantity cannot be negative.";
                                    } else if (inventoryId == null || inventoryId.trim().isEmpty()) {
                                        statusMessage = "No inventory is linked to your vendor account.";
                                    } else {
                                        con.setAutoCommit(false);
                                        try {
                                            int nextProductId = 1001;
                                            String maxIdSql = "SELECT MAX(ProductId) FROM sproutscout.product";
                                            try (PreparedStatement maxStmt = con.prepareStatement(maxIdSql);
                                                 ResultSet maxRs = maxStmt.executeQuery()) {
                                                if (maxRs.next()) {
                                                    int maxVal = maxRs.getInt(1);
                                                    if (!maxRs.wasNull() && maxVal >= 1001) {
                                                        nextProductId = maxVal + 1;
                                                    }
                                                }
                                            }

                                            // Add product to the product table
                                            String insProdSql = "INSERT INTO sproutscout.product (ProductId, Name, Description) VALUES (?, ?, ?)";
                                            try (PreparedStatement insProd = con.prepareStatement(insProdSql)) {
                                                insProd.setInt(1, nextProductId);
                                                insProd.setString(2, pName.trim());
                                                insProd.setString(3, (pDesc != null && !pDesc.trim().isEmpty()) ? pDesc.trim() : null);
                                                insProd.executeUpdate();
                                            }

                                            // Update stock with the new product
                                            String insStockSql = "INSERT INTO sproutscout.stock (InventoryId, ProductId, Price, Quantity) VALUES (?, ?, ?, ?)";
                                            try (PreparedStatement insStock = con.prepareStatement(insStockSql)) {
                                                insStock.setString(1, inventoryId);
                                                insStock.setInt(2, nextProductId);
                                                insStock.setDouble(3, pPrice);
                                                insStock.setInt(4, pQty);
                                                insStock.executeUpdate();
                                            }

                                            con.commit();
                                            selectedProductIdParam = null;
                                            modeParam = null;
                                            statusSuccess = true;
                                            statusMessage = "Product added to your storefront.";
                                        } catch (Exception ex) {
                                            try { con.rollback(); } catch (SQLException ignored) {}
                                            statusMessage = "Error adding product: " + ex.getMessage();
                                        } finally {
                                            try { con.setAutoCommit(true); } catch (SQLException ignored) {}
                                        }
                                    }
                                } catch (NumberFormatException ex) {
                                    statusMessage = "Please enter a valid price and whole-number quantity.";
                                }

                            } else if ("updateProduct".equals(action)) {
                                String pIdStr = request.getParameter("productId");
                                String pName = request.getParameter("productName");
                                String pDesc = request.getParameter("productDescription");
                                String pPriceStr = request.getParameter("productPrice");
                                String pQtyStr = request.getParameter("productQuantity");

                                try {
                                    int pId = Integer.parseInt(pIdStr);
                                    double pPrice = Double.parseDouble(pPriceStr);
                                    int pQty = Integer.parseInt(pQtyStr);

                                    if (pName == null || pName.trim().isEmpty()) {
                                        statusMessage = "Product name is required.";
                                    } else if (pPrice < 0 || pQty < 0) {
                                        statusMessage = "Price and quantity cannot be negative.";
                                    } else {
                                        con.setAutoCommit(false);
                                        try {
                                            // Update product table
                                            String updProdSql = "UPDATE sproutscout.product p " +
                                                              "JOIN sproutscout.stock s ON p.ProductId = s.ProductId " +
                                                              "SET p.Name = ?, p.Description = ? " +
                                                              "WHERE p.ProductId = ? AND s.InventoryId = ?";
                                            try (PreparedStatement updProd = con.prepareStatement(updProdSql)) {
                                                updProd.setString(1, pName.trim());
                                                updProd.setString(2, (pDesc != null && !pDesc.trim().isEmpty()) ? pDesc.trim() : null);
                                                updProd.setInt(3, pId);
                                                updProd.setString(4, inventoryId);
                                                updProd.executeUpdate();
                                            }

                                            // Update stock table
                                            String updStockSql = "UPDATE sproutscout.stock SET Price = ?, Quantity = ? " +
                                                               "WHERE ProductId = ? AND InventoryId = ?";
                                            try (PreparedStatement updStock = con.prepareStatement(updStockSql)) {
                                                updStock.setDouble(1, pPrice);
                                                updStock.setInt(2, pQty);
                                                updStock.setInt(3, pId);
                                                updStock.setString(4, inventoryId);
                                                updStock.executeUpdate();
                                            }

                                            con.commit();
                                            selectedProductIdParam = String.valueOf(pId);
                                            statusSuccess = true;
                                            statusMessage = "Product details updated.";
                                        } catch (Exception ex) {
                                            try { con.rollback(); } catch (SQLException ignored) {}
                                            statusMessage = "Error updating product: " + ex.getMessage();
                                        } finally {
                                            try { con.setAutoCommit(true); } catch (SQLException ignored) {}
                                        }
                                    }
                                } catch (NumberFormatException ex) {
                                    statusMessage = "Invalid product values entered.";
                                }

                            } else if ("deleteProduct".equals(action)) {
                                String pIdStr = request.getParameter("productId");
                                try {
                                    int pId = Integer.parseInt(pIdStr);
                                    con.setAutoCommit(false);
                                    try {
                                        String delStockSql = "DELETE FROM sproutscout.stock WHERE ProductId = ? AND InventoryId = ?";
                                        try (PreparedStatement delStock = con.prepareStatement(delStockSql)) {
                                            delStock.setInt(1, pId);
                                            delStock.setString(2, inventoryId);
                                            delStock.executeUpdate();
                                        }

                                        String delProdSql = "DELETE FROM sproutscout.product WHERE ProductId = ?";
                                        try (PreparedStatement delProd = con.prepareStatement(delProdSql)) {
                                            delProd.setInt(1, pId);
                                            delProd.executeUpdate();
                                        }

                                        con.commit();
                                        selectedProductIdParam = null;
                                        statusSuccess = true;
                                        statusMessage = "Product removed from your inventory and product catalog.";
                                    } catch (Exception ex) {
                                        try { con.rollback(); } catch (SQLException ignored) {}
                                        statusMessage = "Error removing product: " + ex.getMessage();
                                    } finally {
                                        try { con.setAutoCommit(true); } catch (SQLException ignored) {}
                                    }
                                } catch (NumberFormatException ex) {
                                    statusMessage = "Invalid product ID.";
                                }
                            }
                        }

                        // Load vendor's products from stock + product
                        List<StorefrontProduct> products = new ArrayList<>();
                        String listSql = "SELECT p.ProductId, p.Name, p.Description, s.Price, s.Quantity " +
                                         "FROM sproutscout.stock s " +
                                         "JOIN sproutscout.product p ON s.ProductId = p.ProductId " +
                                         "WHERE s.InventoryId = ? ORDER BY p.ProductId";
                        try (PreparedStatement lStmt = con.prepareStatement(listSql)) {
                            lStmt.setString(1, inventoryId);
                            try (ResultSet lRs = lStmt.executeQuery()) {
                                while (lRs.next()) {
                                    StorefrontProduct sp = new StorefrontProduct();
                                    sp.productId = lRs.getInt("ProductId");
                                    sp.name = lRs.getString("Name");
                                    sp.description = lRs.getString("Description");
                                    sp.price = lRs.getDouble("Price");
                                    sp.quantity = lRs.getInt("Quantity");
                                    products.add(sp);
                                }
                            }
                        }

                        boolean showAddMode = "add".equals(modeParam);
                        StorefrontProduct activeProduct = null;
                        if (!showAddMode && selectedProductIdParam != null && !selectedProductIdParam.trim().isEmpty()) {
                            for (StorefrontProduct sp : products) {
                                if (String.valueOf(sp.productId).equals(selectedProductIdParam.trim())) {
                                    activeProduct = sp;
                                    break;
                                }
                            }
                        }
        %>
                        <a href="sproutscout-vendor-home.jsp?vendor=<%= java.net.URLEncoder.encode(vendorName, "UTF-8") %>" class="back-btn">&larr; View Public Vendor Page</a>

                        <!-- Top Banner Vendor Details Box -->
                        <div class="market-banner">
                            <h1 class="market-title"><%= escapeHtml(vendorName) %> Storefront</h1>
                            <form method="post" action="sproutscout-vendor-storefront.jsp<%= (activeProduct != null ? "?productId=" + activeProduct.productId : (showAddMode ? "?mode=add" : "")) %>">
                                <input type="hidden" name="action" value="updateVendor" />
                                <input type="hidden" id="vendorTypeInput" name="vendorType" value="<%= escapeHtml(vendorType != null ? vendorType : "") %>" />

                                <div class="vendor-top-row">
                                    <div class="storefront-field vendor-name-field">
                                        <label for="editVendorName">Vendor Name</label>
                                        <input type="text" id="editVendorName" name="vendorName"
                                               value="<%= escapeHtml(vendorName) %>" required />
                                    </div>

                                    <div class="storefront-field vendor-type-field">
                                        <label>Vendor Type</label>
                                        <div class="vendor-type-tag-group" id="vendorTypeTags">
                                            <% for (String typeOption : availableVendorTypes) {
                                                   boolean isTypeSelected = typeOption.equals(vendorType);
                                            %>
                                                <button type="button"
                                                        class="vendor-type-option-btn <%= isTypeSelected ? "selected" : "" %>"
                                                        data-type="<%= escapeHtml(typeOption) %>"
                                                        onclick="selectVendorTypeTag(this)">
                                                    &#128278; <%= escapeHtml(typeOption) %>
                                                </button>
                                            <% } %>
                                        </div>
                                    </div>
                                </div>

                                <div class="storefront-form-grid">
                                    <div class="storefront-field full-width">
                                        <label for="editVendorDescription">Description</label>
                                        <textarea id="editVendorDescription" name="vendorDescription"
                                                  placeholder="Describe your booth, specialties, and products..."><%= escapeHtml(vendorDescription) %></textarea>
                                    </div>
                                </div>

                                <div class="storefront-actions-row">
                                    <button type="submit" class="btn-storefront-save">Update Details</button>
                                </div>
                            </form>
                        </div>

                        <% if (statusMessage != null) { %>
                            <div class="review-message <%= statusSuccess ? "review-success" : "review-error" %>">
                                <%= escapeHtml(statusMessage) %>
                            </div>
                        <% } %>

                        <!-- Dynamic 2-Column Storefront Management Layout -->
                        <div class="storefront-container">

                            <!-- Left Column: Product Cards + Search + Add Button -->
                            <div class="vendor-sidebar">
                                <div class="sidebar-header-row">
                                    <h3 class="sidebar-heading">Storefront Products (<%= products.size() %>)</h3>
                                    <a href="sproutscout-vendor-storefront.jsp?mode=add"
                                       class="btn-add-product-plus <%= (activeProduct == null) ? "active" : "" %>"
                                       title="Add New Product"
                                       aria-label="Add New Product">+</a>
                                </div>

                                <input
                                    type="text"
                                    id="storefrontProductSearch"
                                    class="store-search-bar"
                                    placeholder="Search for available products"
                                    onkeyup="filterAndHighlightProducts()"
                                />

                                <ul class="storefront-product-stack" id="storefrontProductNavList">
                                    <% if (products.isEmpty()) { %>
                                        <li class="no-products">No products in inventory yet.</li>
                                    <% } else {
                                        for (StorefrontProduct sp : products) {
                                            boolean isSelected = (activeProduct != null && activeProduct.productId == sp.productId);
                                    %>
                                            <li class="storefront-product-card <%= isSelected ? "active" : "" %>">
                                                <a href="sproutscout-vendor-storefront.jsp?productId=<%= sp.productId %>"
                                                   class="storefront-product-select-link">
                                                    <h4 class="storefront-card-title"><%= escapeHtml(sp.name) %></h4>
                                                    <p class="storefront-card-desc"><%= escapeHtml(sp.description != null ? sp.description : "No description") %></p>
                                                    <div class="storefront-card-footer">
                                                        <span class="storefront-card-price">$<%= String.format("%.2f", sp.price) %></span>
                                                        <span class="storefront-card-qty">Qty: <%= sp.quantity %></span>
                                                    </div>
                                                </a>
                                            </li>
                                    <%  }
                                    } %>
                                </ul>
                            </div>

                            <!-- Right Column: Either Selected Product Edit Box OR Add New Product Box -->
                            <div class="storefront-main">
                                <div class="storefront-manager-grid">

                                    <% if (activeProduct != null) { %>
                                        <!-- Selected Product Edit Box Only -->
                                        <div class="storefront-panel-card">
                                            <h3>Selected Product Details</h3>
                                            <form id="updateProductForm" method="post" action="sproutscout-vendor-storefront.jsp?productId=<%= activeProduct.productId %>">
                                                <input type="hidden" name="action" value="updateProduct" />
                                                <input type="hidden" name="productId" value="<%= activeProduct.productId %>" />

                                                <div class="storefront-form-grid">
                                                    <div class="storefront-field">
                                                        <label for="editProductName">Product Name</label>
                                                        <input type="text" id="editProductName" name="productName"
                                                               value="<%= escapeHtml(activeProduct.name) %>" required />
                                                    </div>
                                                    <div class="storefront-field">
                                                        <label for="editProductPrice">Price ($)</label>
                                                        <input type="number" step="0.01" min="0" id="editProductPrice" name="productPrice"
                                                               value="<%= String.format(java.util.Locale.US, "%.2f", activeProduct.price) %>" required />
                                                    </div>
                                                    <div class="storefront-field">
                                                        <label for="editProductQty">Quantity</label>
                                                        <input type="number" min="0" id="editProductQty" name="productQuantity"
                                                               value="<%= activeProduct.quantity %>" required />
                                                    </div>
                                                    <div class="storefront-field full-width">
                                                        <label for="editProductDesc">Description</label>
                                                        <textarea id="editProductDesc" name="productDescription"><%= escapeHtml(activeProduct.description) %></textarea>
                                                    </div>
                                                </div>
                                            </form>

                                            <div class="storefront-actions-split">
                                                <button type="submit" form="updateProductForm" class="btn-storefront-save">Save Product Changes</button>

                                                <form method="post" action="sproutscout-vendor-storefront.jsp" style="margin: 0;"
                                                      onsubmit="return confirm('Remove this product from your inventory and product catalog?');">
                                                    <input type="hidden" name="action" value="deleteProduct" />
                                                    <input type="hidden" name="productId" value="<%= activeProduct.productId %>" />
                                                    <button type="submit" class="btn-storefront-delete">Delete Product</button>
                                                </form>
                                            </div>
                                        </div>
                                    <% } else { %>
                                        <!-- Default Add New Product Box -->
                                        <div class="storefront-panel-card">
                                            <h3>Add New Product</h3>
                                            <form method="post" action="sproutscout-vendor-storefront.jsp">
                                                <input type="hidden" name="action" value="addProduct" />
                                                <div class="storefront-form-grid">
                                                    <div class="storefront-field">
                                                        <label for="newProductName">Product Name</label>
                                                        <input type="text" id="newProductName" name="productName" required />
                                                    </div>
                                                    <div class="storefront-field">
                                                        <label for="newProductPrice">Price ($)</label>
                                                        <input type="number" step="0.01" min="0" id="newProductPrice" name="productPrice" required />
                                                    </div>
                                                    <div class="storefront-field">
                                                        <label for="newProductQty">Quantity</label>
                                                        <input type="number" min="0" id="newProductQty" name="productQuantity" required />
                                                    </div>
                                                    <div class="storefront-field full-width">
                                                        <label for="newProductDesc">Description</label>
                                                        <textarea id="newProductDesc" name="productDescription"></textarea>
                                                    </div>
                                                </div>
                                                <div class="storefront-actions-row">
                                                    <button type="submit" class="btn-storefront-save">Add Product</button>
                                                </div>
                                            </form>
                                        </div>
                                    <% } %>

                                </div>
                            </div>

                        </div>
        <%
                    }
                } catch (Exception e) {
                    out.println("<div class='error-msg'>Database Error: " + escapeHtml(e.getMessage()) + "</div>");
                } finally {
                    if (con != null) try { con.close(); } catch (SQLException ignored) {}
                }
            }
        %>
    </div>

    <footer class="footer">
        <p>&copy; 2026 SproutScout. Connecting communities with local farmers markets.</p>
    </footer>

    <script>
        function selectVendorTypeTag(clickedBtn) {
            var hiddenInput = document.getElementById("vendorTypeInput");
            var buttons = document.querySelectorAll("#vendorTypeTags .vendor-type-option-btn");
            var chosenType = clickedBtn.getAttribute("data-type");

            for (var i = 0; i < buttons.length; i++) {
                buttons[i].classList.remove("selected");
            }
            clickedBtn.classList.add("selected");
            if (hiddenInput) {
                hiddenInput.value = chosenType;
            }
        }

        function filterAndHighlightProducts() {
            var input = document.getElementById("storefrontProductSearch");
            var query = input.value.trim().toLowerCase();
            var list = document.getElementById("storefrontProductNavList");
            if (!list) return;

            var cards = list.getElementsByClassName("storefront-product-card");
            for (var i = 0; i < cards.length; i++) {
                var linkEl = cards[i].getElementsByClassName("storefront-product-select-link")[0];
                var textValue = (linkEl.textContent || linkEl.innerText).toLowerCase();

                if (query === "") {
                    cards[i].style.display = "";
                    cards[i].classList.remove("search-match");
                } else if (textValue.indexOf(query) > -1) {
                    cards[i].style.display = "";
                    cards[i].classList.add("search-match");
                } else {
                    cards[i].style.display = "none";
                    cards[i].classList.remove("search-match");
                }
            }
        }
    </script>

</body>
</html>
