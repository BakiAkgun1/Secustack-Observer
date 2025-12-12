from flask import Flask, request, jsonify
import logging
import time
import os

app = Flask(__name__)
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

@app.route('/health', methods=['GET'])
def health():
    logger.info("Health check endpoint called")
    return jsonify({"status": "healthy", "service": "flask-api"}), 200

@app.route('/login', methods=['POST'])
def login():
    data = request.get_json()
    username = data.get('username', '') if data else ''
    password = data.get('password', '') if data else ''
    
    # Basit doğrulama simülasyonu
    if username and password:
        logger.info(f"Login attempt: {username} from {request.remote_addr}")
        return jsonify({
            "message": "Login successful",
            "user": username,
            "timestamp": time.time()
        }), 200
    logger.warning(f"Failed login attempt from {request.remote_addr}")
    return jsonify({"error": "Invalid credentials"}), 401

@app.route('/data', methods=['GET'])
def get_data():
    api_key = request.headers.get('X-API-Key', '')
    
    logger.info(f"Data endpoint called from {request.remote_addr}")
    
    if api_key == 'test-api-key-123':
        return jsonify({
            "data": [
                {"id": 1, "name": "Item 1", "value": "Secret Data 1"},
                {"id": 2, "name": "Item 2", "value": "Secret Data 2"}
            ],
            "timestamp": time.time()
        }), 200
    
    logger.warning(f"Unauthorized access attempt to /data from {request.remote_addr}")
    return jsonify({"error": "Unauthorized"}), 403

@app.route('/api/users', methods=['GET'])
def get_users():
    logger.info(f"Users endpoint called from {request.remote_addr}")
    return jsonify({
        "users": [
            {"id": 1, "username": "admin", "role": "administrator"},
            {"id": 2, "username": "user1", "role": "user"}
        ]
    }), 200

if __name__ == '__main__':
    port = int(os.environ.get('PORT', 5000))
    app.run(host='0.0.0.0', port=port, debug=True)

