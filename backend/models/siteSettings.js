const mongoose = require('mongoose');
const SiteSettingsSchema = new mongoose.Schema({
  companyName:{type:String,default:'LMS Platform'}, tagline:{type:String,default:'Learn. Grow. Succeed.'},
  primaryColor:{type:String,default:'#5f82f3'}, secondaryColor:{type:String,default:'#2a2580'},
  logoUrl:{type:String,default:''}, updatedBy:{type:mongoose.Schema.Types.ObjectId,ref:'User'},
  updatedAt:{type:Date,default:Date.now}
});
SiteSettingsSchema.statics.getSettings = async function(){ let s=await this.findOne(); if(!s) s=await this.create({}); return s; };
SiteSettingsSchema.pre('save', function(){ this.updatedAt=Date.now(); });
module.exports = mongoose.model('SiteSettings', SiteSettingsSchema);
