<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<%
    // Check if a user session is active globally and handle errors if necessary
    String navbarUserEmail = (String) session.getAttribute("userEmail");
    String navbarUserType = (String) session.getAttribute("userType");
    String errorParam = request.getParameter("error");
%>
<!-- Top Navigation Bar -->
<nav class="navbar">
    <a href="sproutscout-home.jsp" class="nav-brand">🌱 SproutScout</a>
    <ul class="nav-links">
        
        <% if (navbarUserEmail == null || navbarUserEmail.isEmpty()) { %>
            <!-- Default Customer (Logged out) View                 -->
            <li><a href="sproutscout-home.jsp">Markets</a></li>
            <li><a href="sproutscout-all-vendors.jsp">Vendors</a></li>
            <li><a href="sproutscout-about.jsp">About Us</a></li>
            <li><a class="login-nav-btn" onclick="openLoginModal()">Login</a></li>

        <% } else { %>   
            <% if ("Vendor".equals(navbarUserType)) { %>
                <!-- Vendor Nav Links -->
                <li><a href="sproutscout-home.jsp">Markets</a></li>
                <li><a href="sproutscout-all-suppliers.jsp">Suppliers</a></li>
                <li><a href="sproutscout-vendor-storefront.jsp">My Storefront</a></li>
                <li><a href="sproutscout-supplier-portal.jsp">Requests</a></li>
                <li><a href="sproutscout-about.jsp">About Us</a></li>

            <% } else if ("Supplier".equals(navbarUserType)) { %>
                <!-- Supplier Nav Links -->
                <li><a href="sproutscout-home.jsp">Markets</a></li>
                <li><a href="sproutscout-all-vendors.jsp">Vendors</a></li>
                <li><a href="sproutscout-supplier-catalog.jsp">My Catalog</a></li>
                <li><a href="sproutscout-supplier-portal.jsp">Requests</a></li>
                <li><a href="sproutscout-about.jsp">About Us</a></li>

            <% } else { %>
                <!-- Customer Nav Links -->
                <li><a href="sproutscout-home.jsp">Markets</a></li>
                <li><a href="sproutscout-all-vendors.jsp">Vendors</a></li>
                <li><a href="sproutscout-customer-reviews.jsp">My Reviews</a></li>
                <li><a href="sproutscout-about.jsp">About Us</a></li>
            <% } %>
            
            <!-- Shared Logged-In User Info & Logout Button -->
            <li class="user-auth-info" style="display: flex; align-items: center; gap: 15px;">
                <div style="display: flex; flex-direction: column; text-align: right; line-height: 1.2;">
                    <span class="nav-user-email" style="font-size: 0.9rem;"><%= navbarUserEmail %></span>
                    
                    <% if ("Vendor".equals(navbarUserType)) { %>
                        <span class="user-type">Vendor</span>
                    <% } else if ("Supplier".equals(navbarUserType)) { %>
                        <span class="user-type">Supplier</span>
                    <% } else { %>
                        <span class="user-type">Customer</span>
                    <% } %>
                </div>
            
                <form action="sproutscout-auth.jsp?action=logout" method="post" style="margin: 0; display: inline;">
                    <button type="submit" class="login-nav-btn ">Logout</button>
                </form>
            </li>
        <% } %>
    </ul>
</nav>

<!-- Pop-up Login Box (Automatically stays open if there is an error) -->
<div id="loginModal" class="modal-overlay" <%= ("invalid_login".equals(errorParam)) ? "style='display: flex;'" : "" %>>
    <div class="login-modal-box">
        <span class="close-btn" onclick="closeLoginModal()">&times;</span>
        <h3>Account Login</h3>
        
        <!-- Visible Error Message -->
        <% if ("invalid_login".equals(errorParam)) { %>
            <div style="background-color: #fadbd8; color: #c0392b; padding: 10px; border-radius: 6px; font-size: 0.85rem; margin-bottom: 12px; text-align: center;">
                User, email, and password do not match. Please try again.
            </div>
        <% } %>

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

<!-- Global Login Modal Script -->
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
</script>