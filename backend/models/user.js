const mongoose = require('mongoose');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const crypto = require('crypto');

const UserSchema = new mongoose.Schema({
  name:{ type:String, required:true },
  email:{ type:String, required:true, unique:true, match:[/^\w+([\.-]?\w+)*@\w+([\.-]?\w+)*(\.\w{2,3})+$/,'Invalid email'] },
  password:{ type:String, required:true, minlength:6, select:false },
  role:{ type:String, enum:['super_admin','admin','trainer','learner'], default:'learner' },
  organizationId:{ type:mongoose.Schema.Types.ObjectId, ref:'Organization' },
  isActive:{ type:Boolean, default:true },
  profilePhoto:{ type:String, default:null },
  emailAlertsEnabled:{ type:Boolean, default:true },
  createdByAdmin:{ type:mongoose.Schema.Types.ObjectId, ref:'User', default:null },
  savedArticles:[{ type:mongoose.Schema.Types.ObjectId, ref:'Article' }],
  resetPasswordToken:String,
  resetPasswordExpire:Date,
  createdAt:{ type:Date, default:Date.now }
});

UserSchema.pre('save', async function() {
  if (!this.isModified('password')) return;
  const salt = await bcrypt.genSalt(10);
  this.password = await bcrypt.hash(this.password, salt);
});
UserSchema.methods.getSignedJwtToken = function() {
  return jwt.sign({ id:this._id, role:this.role }, process.env.JWT_SECRET, { expiresIn:'30d' });
};
UserSchema.methods.matchPassword = async function(entered) { return await bcrypt.compare(entered, this.password); };
UserSchema.methods.generatePasswordResetToken = function() {
  const token = crypto.randomBytes(20).toString('hex');
  this.resetPasswordToken = crypto.createHash('sha256').update(token).digest('hex');
  this.resetPasswordExpire = Date.now() + 10*60*1000;
  return token;
};
module.exports = mongoose.model('User', UserSchema);
